#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_DIR="$DOTFILES_DIR/config"

# Source nix if available (needed on Coder workspaces where nix isn't in PATH yet)
if [ -f /etc/profile.d/nix.sh ]; then
  source /etc/profile.d/nix.sh
fi

log()  { printf '  \033[1;32m%s\033[0m  %s\n' "$1" "$2"; }
warn() { printf '  \033[1;33m%s\033[0m  %s\n' "$1" "$2"; }
err()  { printf '  \033[1;31m%s\033[0m  %s\n' "$1" "$2"; }

header() {
  echo ""
  printf '\033[1;34m==> %s\033[0m\n' "$1"
}

# --- Platform ---
# Windows (Git Bash) gets the Claude and PowerToys configs and the keyboard registry settings
# in windows/: no Oh My Zsh, packages or shell change.
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    windows=true
    # Plain `ln -s` copies the file in Git Bash. This makes real symlinks (needs Developer Mode or admin).
    export MSYS=winsymlinks:nativestrict
    ;;
  *) windows=false ;;
esac

# --- Require a package manager ---
# Homebrew or Nix on macOS; on Debian/Ubuntu, apt is enough (zellij and mise come from upstream).
if ! $windows && ! command -v brew >/dev/null 2>&1 && ! command -v nix >/dev/null 2>&1 \
  && ! command -v apt-get >/dev/null 2>&1; then
  err "ERROR" "No package manager found (install Homebrew or Nix)"
  exit 1
fi

# --- Target resolution ---
# Most files: config/<app>/<path> → ~/.config/<app>/<path>
# Exceptions handled by case statements in resolve_target.

resolve_target() {
  local rel="$1"
  local top_dir="${rel%%/*}"
  local rest="${rel#*/}"

  # File-level overrides (files that don't follow any directory convention)
  case "$rel" in
    vim/vimrc)     echo "$HOME/.vimrc" ;;
    zsh/zshrc)     echo "$HOME/.zshrc" ;;
    zsh/zshenv)    echo "$HOME/.zshenv" ;;
    ssh/config)
      if [ -n "${CODER_AGENT_ID:-}" ]; then
        return 1  # skip on Coder workspaces — startup script manages SSH config
      fi
      echo "$HOME/.ssh/config" ;;
    git/gitconfig) echo "$HOME/.gitconfig" ;;
    *)
      # Directory-level overrides
      case "$top_dir" in
        claude)  echo "$HOME/.claude/$rest" ;;
        ghostty)
          if [[ "$(uname)" == "Darwin" ]]; then
            echo "$HOME/Library/Application Support/com.mitchellh.ghostty/$rest"
          else
            return 1
          fi
          ;;
        powertoys)
          if $windows; then
            echo "$(cygpath -u "$LOCALAPPDATA")/Microsoft/PowerToys/$rest"
          else
            return 1
          fi
          ;;
        *)       echo "$HOME/.config/$rel" ;;
      esac
      ;;
  esac
}

# --- Install Oh My Zsh ---

if ! $windows && [ ! -d "$HOME/.oh-my-zsh" ]; then
  header "Installing Oh My Zsh"
  git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
  log "DONE" "Oh My Zsh installed"
fi

# --- Symlink all config files ---

# Windows links only the configs that apply there; elsewhere, everything but the
# Windows-only PowerToys config.
config_files() {
  if $windows; then
    find "$CONFIG_DIR/claude" "$CONFIG_DIR/powertoys" -type f
  else
    find "$CONFIG_DIR" -path "$CONFIG_DIR/powertoys" -prune -o -type f -print
  fi | sort
}

is_linked() { [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]; }

# --- PowerToys: stop it while its settings are swapped for links ---
# It rewrites its settings files while running, so one could land between the
# backup and the link. Started again after linking so it loads the linked files.

powertoys_exe=""
powertoys_stopped=false

if $windows; then
  for exe in "/c/Program Files/PowerToys/PowerToys.exe" \
             "$(cygpath -u "$LOCALAPPDATA")/PowerToys/PowerToys.exe"; do
    if [ -f "$exe" ]; then powertoys_exe="$exe"; break; fi
  done

  powertoys_pending=false
  while IFS= read -r src; do
    is_linked "$src" "$(resolve_target "${src#$CONFIG_DIR/}")" || { powertoys_pending=true; break; }
  done < <(find "$CONFIG_DIR/powertoys" -type f)

  if $powertoys_pending && powershell.exe -NoProfile -Command \
      'if (Get-Process PowerToys -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }'; then
    header "Stopping PowerToys while its settings are linked"
    if powershell.exe -NoProfile -Command \
        'Get-Process PowerToys* -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction Stop' >/dev/null 2>&1; then
      powertoys_stopped=true
      log "STOP" "PowerToys"
    else
      warn "WARN" "Couldn't stop PowerToys (running as admin?). Linking anyway; restart it afterwards."
    fi
  fi
fi

header "Linking config files"

errors=0
linked=0
skipped=0
backed_up=0

while IFS= read -r src; do
  rel="${src#$CONFIG_DIR/}"

  target="$(resolve_target "$rel")" || { warn "SKIP" "$rel (not supported on this platform)"; continue; }

  # Create parent directory if needed
  mkdir -p "$(dirname "$target")"

  # Already linked correctly — skip
  if is_linked "$src" "$target"; then
    ((skipped++)) || true
    continue
  fi

  # Regular file exists — back it up (don't clobber existing backups)
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    backup="$target.backup"
    if [ -e "$backup" ]; then
      backup="$target.backup.$(date +%s)"
    fi
    mv "$target" "$backup"
    warn "BACKUP" "$target → $backup"
    ((backed_up++)) || true
  fi

  # Stale symlink — remove it
  if [ -L "$target" ]; then
    rm "$target"
  fi

  ln -s "$src" "$target"
  log "LINK" "$target → $rel"
  ((linked++)) || true
done < <(config_files)

log "DONE" "$linked linked, $skipped unchanged, $backed_up backed up"

# --- Windows: PowerToys and keyboard registry settings ---

# True when every value in a .reg file already matches the registry. Handles the
# hex:, dword: and plain "string" lines windows/*.reg uses; anything else (escaped
# strings, multi-line hex) counts as a mismatch, so it gets imported.
reg_file_matches() {
  local key="" line name data want have
  while IFS= read -r line; do
    line="${line%$'\r'}"
    case "$line" in
      ''|\;*|Windows\ Registry*) continue ;;
      \[*\]) key="${line#[}"; key="${key%]}" ;;
      \"*\"=*)
        name="${line#\"}"; name="${name%%\"=*}"
        data="${line#*\"=}"
        case "$data" in
          hex:*)   want="$(printf '%s' "${data#hex:}" | tr -d ',' | tr 'a-f' 'A-F')" ;;
          dword:*) want="0x$(printf '%x' "$((16#${data#dword:}))")" ;;
          \"*\\*)  return 1 ;;
          \"*\")   want="${data#\"}"; want="${want%\"}" ;;
          *)       return 1 ;;
        esac
        # reg query prints "    <name>    REG_<type>    <data>"; keep everything after the type.
        have="$(MSYS_NO_PATHCONV=1 reg query "$key" /v "$name" 2>/dev/null \
          | awk '/ REG_[A-Z_]+/ { sub(/.* REG_[A-Z_]+ +/, ""); sub(/\r$/, ""); print }')" || true
        [ "$have" = "$want" ] || return 1
        ;;
      *) return 1 ;;
    esac
  done < "$1"
}

if $windows; then
  header "PowerToys"

  if [ -z "$powertoys_exe" ]; then
    if command -v winget >/dev/null 2>&1; then
      log "WINGET" "Installing PowerToys..."
      winget install --id Microsoft.PowerToys --exact
      log "DONE" "PowerToys installed. Start it once; it loads the linked settings."
    else
      warn "SKIP" "PowerToys isn't installed and winget wasn't found"
    fi
  elif $powertoys_stopped; then
    PT_EXE="$(cygpath -w "$powertoys_exe")" powershell.exe -NoProfile -Command 'Start-Process $env:PT_EXE'
    log "START" "PowerToys (loads the linked settings)"
  else
    log "OK" "Installed"
  fi

  header "Keyboard registry settings"

  for reg_file in "$DOTFILES_DIR"/windows/*.reg; do
    [ -f "$reg_file" ] || continue
    name="windows/$(basename "$reg_file")"
    if reg_file_matches "$reg_file"; then
      log "OK" "$name already applied"
      continue
    fi
    log "REG" "Importing $name as admin (approve the UAC prompt)..."
    REG_FILE="$(cygpath -w "$reg_file")" powershell.exe -NoProfile -Command \
      'Start-Process reg.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "import", ("`"" + $env:REG_FILE + "`"")' \
      || true
    if reg_file_matches "$reg_file"; then
      log "DONE" "$name applied. Restart Windows for the keyboard changes to take effect."
    else
      err "FAIL" "$name wasn't applied (UAC prompt declined?)"
      ((errors++)) || true
    fi
  done
fi

if [ "$errors" -gt 0 ]; then
  err "FAIL" "$errors error(s) — check output above"
  exit 1
fi

if $windows; then
  echo ""
  log "✓" "All done (Windows: Claude, PowerToys and keyboard settings)"
  exit 0
fi

# --- Install packages (Homebrew preferred, Nix fallback) ---

header "Installing packages"

if command -v brew >/dev/null 2>&1 && [ -f "$DOTFILES_DIR/Brewfile" ]; then
  log "BREW" "Installing from Brewfile..."
  brew bundle --file="$DOTFILES_DIR/Brewfile"
  log "DONE" "Homebrew packages installed"
elif command -v nix >/dev/null 2>&1 && [ -f "$DOTFILES_DIR/flake.nix" ]; then
  log "NIX" "Installing from flake.nix..."
  if nix profile list 2>/dev/null | grep -q "dotfiles-tools"; then
    nix profile upgrade dotfiles-tools
    log "DONE" "Nix packages upgraded"
  else
    nix profile install "$DOTFILES_DIR"
    log "DONE" "Nix packages installed"
  fi
elif command -v apt-get >/dev/null 2>&1; then
  # Debian/Ubuntu (e.g. a headless server): the shell tools from the archive,
  # plus zellij and mise from upstream since neither is packaged.
  apt_packages=(zsh starship atuin direnv fzf gh unzip)
  if [ -t 0 ] || sudo -n true 2>/dev/null; then
    log "APT" "Installing ${apt_packages[*]}..."
    sudo apt-get install -y "${apt_packages[@]}"
    log "DONE" "apt packages installed"
  else
    warn "SKIP" "No terminal for sudo. Run: sudo apt-get install -y ${apt_packages[*]}"
  fi

  mkdir -p "$HOME/.local/bin"
  if ! command -v zellij >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/zellij" ]; then
    log "ZELLIJ" "Downloading the latest release to ~/.local/bin..."
    curl -fsSL "https://github.com/zellij-org/zellij/releases/latest/download/zellij-$(uname -m)-unknown-linux-musl.tar.gz" \
      | tar -xz -C "$HOME/.local/bin" zellij
    log "DONE" "zellij $("$HOME/.local/bin/zellij" --version | awk '{print $2}') installed"
  fi
  if ! command -v mise >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/mise" ]; then
    log "MISE" "Installing via mise.run to ~/.local/bin..."
    curl -fsSL https://mise.run | MISE_INSTALL_PATH="$HOME/.local/bin/mise" sh
    log "DONE" "mise installed"
  fi
fi

# --- Set default shell to zsh ---

header "Shell"

zsh_path="$(command -v zsh 2>/dev/null || true)"
if [ -z "$zsh_path" ]; then
  warn "SKIP" "zsh not found"
elif [ "$SHELL" = "$zsh_path" ]; then
  log "OK" "Already using $zsh_path"
else
  if ! grep -qx "$zsh_path" /etc/shells 2>/dev/null; then
    echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
  fi
  if sudo chsh -s "$zsh_path" "$(whoami)" 2>/dev/null \
    || chsh -s "$zsh_path" 2>/dev/null; then
    log "SHELL" "Default shell set to $zsh_path"
  else
    warn "SKIP" "Could not change default shell to zsh"
  fi
fi

echo ""
log "✓" "All done"
