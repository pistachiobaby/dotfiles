# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

Personal dotfiles for macOS, with Linux support and a Windows subset. Configs are stored in `config/` and symlinked to their home directory locations by `install.sh`. On Windows (Git Bash) only `config/claude/` and `config/powertoys/` are linked, and each `windows/*.reg` is imported as admin when the registry differs.

## Installation

```bash
./install.sh
```

This creates symlinks from `config/` to `~/.config/`, `~/.claude/`, `~/.vimrc`, `~/.zshrc`, etc. Existing files are backed up to `*.backup`.

To add a new config: add the source file under `config/`, then add a `source:target` entry to the `links` array in `install.sh`.

## Architecture

### Symlink Mapping

`install.sh` auto-discovers files in `config/` and symlinks them to their home directory targets. The script handles conflict detection, backup, stale symlink replacement, and parent directory creation.

### Shell Environment (zsh)

`config/zsh/zshrc` sets up Oh My Zsh, Atuin (shell history sync), and auto-starts Zellij. It wraps `brew` to auto-update `Brewfile` on install/uninstall/tap changes. Key aliases: `p=pnpm`, `zdev` for Gadget dev layout, `claude` runs with `--dangerously-skip-permissions`.

### Zellij Integration

The terminal multiplexer setup has two layers:
- **config.kdl**: Keybindings (vim-style, cleared defaults), plugin aliases, general settings
- **layouts/**: Predefined pane arrangements (`default.kdl` for stacked, `gadget-dev.kdl` for work)

### Claude Code Hooks

Two hooks in `config/claude/hooks/` integrate Claude sessions with the terminal:
- **notify.sh**: Sends macOS notifications on permission/idle prompts, includes Zellij tab name and session info, clicking focuses the correct tab in Ghostty
- **rename-tab.sh**: On session stop, feeds the transcript to Claude (Haiku) to generate a 2-4 word tab title for the Zellij pane

### Keyboard Remapping

Karabiner maps Caps Lock to Ctrl and Right Cmd+hjkl to arrow keys. Vim config maps `fd` to Escape and uses Space as leader.

On Windows, PowerToys Keyboard Manager (`config/powertoys/Keyboard Manager/default.json`) maps a Mac keyboard's Cmd (the Windows key) shortcuts to Ctrl and Option+arrows to word jumps. PowerToys runs as administrator (`run_elevated` in `config/powertoys/settings.json`): a non-admin keyboard hook doesn't see keys typed into admin windows, so in an admin game the Cmd remaps went dead and Windows got the raw Win shortcut (Cmd+Shift+3 opened a taskbar app). `windows/keyboard.reg` maps Caps Lock to Ctrl and F13 to Print Screen in the keyboard driver, frees Win+L, and sets the shortest key repeat delay. Don't remap Cmd in the driver: Synergy forwards keys to a Mac and needs Cmd to stay the Windows key. Cmd+Tab sends right Alt+Tab (`165;9`), not left: while the Option shortcuts trigger on left Alt (`164`), Keyboard Manager won't keep a left Alt it sent held, so the switcher flips once and closes instead of staying open while Cmd is down.

### Package Management

Two package managers are supported. `install.sh` prefers Homebrew and falls back to Nix. If neither is available, it exits early.

- **Homebrew** (`Brewfile`): Full package set including CLI tools, GUI apps (casks), and VS Code extensions. The shell `brew` wrapper automatically keeps the Brewfile in sync.
- **Nix** (`flake.nix`): CLI tools only (no casks or VS Code extensions). Uses `nix profile install` with a `buildEnv` derivation called `dotfiles-tools`.

To update Nix packages: `nix flake update` then `nix profile upgrade dotfiles-tools`
