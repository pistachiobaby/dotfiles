# Dotfiles

The user manages dotfiles in a `~/dotfiles/` repo so configs are version-controlled and portable across machines. Config files in `~/.config/` should be symlinked from `~/dotfiles/config/`, not created as regular files. When creating or modifying a config file:

1. Write the file to `~/dotfiles/config/<name>` (or the appropriate subdirectory)
2. Symlink it back to `~/.config/<name>`

If a config file already exists as a regular file in `~/.config/`, move it into `~/dotfiles/config/` and replace it with a symlink.

In the dotfiles repo, commit straight to `main` and push after each change, without asking first: no branches, no pull requests. Commit only the files your change touched; leave other uncommitted work alone.

On Windows, `./install.sh` from Git Bash links `config/claude/` into `~/.claude/` and `config/powertoys/` into `%LOCALAPPDATA%\Microsoft\PowerToys\`, imports each `windows/*.reg` as admin when the registry differs, and skips everything else. Windows registry and system settings go in `windows/*.reg`, not `config/`. Make links there with `MSYS=winsymlinks:nativestrict ln -s`, because a plain `ln -s` in Git Bash copies the file instead of linking it.
