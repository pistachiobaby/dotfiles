# dotfiles

Personal dotfiles for macOS. One script sets up everything — symlinks configs and installs packages.

## Setup

Requires [Homebrew](https://brew.sh) or [Nix](https://nixos.org/download/).

```bash
git clone https://github.com/pistachiobaby/dotfiles.git ~/dotfiles
cd ~/dotfiles && ./install.sh
```

`install.sh` does two things:

1. Symlinks everything in `config/` to the right place (`~/.config/`, `~/.zshrc`, etc.)
2. Installs packages via Homebrew (`Brewfile`) or Nix (`flake.nix`) as a fallback

Existing files are backed up before being replaced. Running it again is safe — it skips links that are already correct.

### Windows

Run the same two commands from Git Bash, with Developer Mode on (or an admin shell) so it can create symlinks. On Windows `install.sh`:

1. Links `config/claude/` into `~/.claude/` and `config/powertoys/` into `%LOCALAPPDATA%\Microsoft\PowerToys\`. It stops PowerToys while it swaps the files in and starts it again afterwards.
2. Installs PowerToys with winget if it's missing.
3. Imports `windows/keyboard.reg` as admin (one UAC prompt) when its values differ from the registry. Restart Windows after the first import.

It skips Oh My Zsh, packages and the shell change.

Two PowerToys files stay out of the repo: PowerToys Run's settings, because it writes the current time into them on every start, and Mouse Without Borders', because they hold its pairing key. Modules that watch their settings file, such as PowerToys Run, don't see changes made through a file symlink, so a module setting changed in PowerToys Settings may only apply after PowerToys restarts. Keyboard Manager reloads by message and isn't affected.

The statusline needs `jq`, and its PR link needs `gh`: `winget install jqlang.jq GitHub.cli`.

## What's in here

```
config/
├── atuin/        Shell history sync
├── claude/       Claude Code hooks, rules, skills, keybindings
├── gh/           GitHub CLI
├── ghostty/      Terminal (Dracula+, BlexMono Nerd Font)
├── git/          User config, global gitignore
├── karabiner/    Caps Lock → Ctrl, Right Cmd+hjkl → arrows
├── powertoys/    Windows: Mac-style Cmd shortcuts, hjkl arrows, module settings
├── ssh/          SSH client config
├── vim/          fd → Esc, Space leader, visual line movement
├── zellij/       Multiplexer config and layouts
└── zsh/          Oh My Zsh, aliases, brew wrapper, Zellij auto-start
```

### Shell

Zsh with Oh My Zsh, Starship prompt, Atuin for history, and Zellij as the multiplexer. A `brew` wrapper auto-regenerates the `Brewfile` on any install/uninstall so it stays in sync without thinking about it.

Useful aliases: `p` (pnpm), `k` (kubectl), `zdev` (Gadget dev layout), `zstop` / `Ctrl+Q` (kill all panes), `dev-fucked` (nuke common dev ports).

### Zellij

Vim-style keybindings with cleared defaults. Two layouts: a default stacked layout and `gadget-dev` for backend work.

### Claude Code

Two terminal hooks integrate Claude sessions with Zellij:
- **notify.sh** — macOS notifications on permission prompts and idle, clicking focuses the right Ghostty tab
- **rename-tab.sh** — auto-names Zellij tabs with a 2-4 word summary of the session

Plus custom skills (git workflow, PR overviews, Slack writeups) and global rules for commit style, email tone, and technical writing.

### Keyboard

Karabiner remaps Caps Lock to Ctrl and Right Cmd+hjkl to arrow keys. Vim maps `fd` to Escape.

On Windows with a Mac keyboard, Cmd arrives as the Windows key and Option as Alt. PowerToys Keyboard Manager turns Cmd shortcuts into their Ctrl versions (Cmd+C → Ctrl+C, Cmd+Tab → Alt+Tab, Cmd+←/→ → Home/End), makes Option+←/→ jump words, and maps Right Cmd or Right Option+hjkl to arrows. PowerToys is set to run as administrator, because Windows hides keys typed into admin windows (MapleStory, for one) from programs that aren't. `windows/keyboard.reg` holds the settings underneath it: Caps Lock → Ctrl and F13 → Print Screen in the keyboard driver, so they work everywhere; Win+L freed from locking so Cmd+L can be Ctrl+L; and the shortest key repeat delay (~250 ms) at the fastest repeat rate. Cmd stays the Windows key in the driver on purpose: Synergy forwards it to the Mac as Cmd.

## Adding a new config

Drop the file under `config/<app>/` and it gets symlinked automatically on the next `./install.sh` run. The default target is `~/.config/<app>/...` — see `resolve_target()` in `install.sh` for exceptions.

## Credits

Heavily based on [scott-rc/dotfiles](https://github.com/scott-rc/dotfiles). For general dotfiles inspiration and best practices, see [dotfiles.github.io](https://dotfiles.github.io/).
