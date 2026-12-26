# Agent notes for dotfiles

The public base of Jason's dotfiles: a chezmoi source plus the `dotfiles` command that applies it
together with any private layers. README.md says what lives where.

Setting up a work machine, or starting or leaving a job: follow `PLAYBOOK.md` in the private `dotjob`
repo (`~/.local/share/chezmoi-layers/dotjob` once cloned).

Where to look:

- `home/` is the chezmoi source (see `.chezmoiroot`). chezmoi renames files on the way out:
  `dot_zshrc.tmpl` becomes `~/.zshrc`, `private_` sets mode 600 or 700, `.tmpl` means a Go
  template, `symlink_` writes a link, and `modify_` scripts rewrite an existing file from stdin.
- `cli/dotfiles` is the command. Each subcommand is one file in `cli/commands/<name>.sh` that starts
  with a `#USAGE` block: its [usage](https://usage.jdx.dev) spec. `cli/lib/spec.sh` assembles the
  full spec (`dotfiles __spec`) from those blocks and from plugins' `#USAGE` lines, read without
  running them. Help, the interactive menu (`cli/commands/_menu.sh`), `docs/cli.md` and zsh
  completion all come from it. After changing a spec, run `scripts/gen-docs.sh`; CI fails when the
  generated files are stale or the spec does not lint. For an MCP view of every command, run
  `dotfiles __spec > /tmp/dotfiles.kdl` and point a client at `usage mcp -f /tmp/dotfiles.kdl`.
  Shared helpers, including the layer list, are in `cli/lib/common.sh`. The CLI must run on stock
  macOS bash 3.2: no associative arrays, no `mapfile`, no `${var,,}`.
- `cli/setup/NN-<step>.sh` are `dotfiles setup`'s steps, run in name order. Each sets `title` and
  defines `check` (reads the real state, succeeds when done) and `fix`. Ask questions only through
  `cli/lib/prompt.sh` (`ask`, `confirm`, `require`), which skip prompts without a terminal or with
  `--yes`, and give every question a flag in `cli/commands/setup.sh`. `install.sh` bootstraps a
  fresh Mac and hands off to setup.
- `Brewfile` and `Brewfile.personal` list Homebrew packages; change them with `dotfiles install`
  and `dotfiles remove`, which also commit. `home/run_onchange_after_brew-bundle.sh.tmpl` installs
  from them when they change; `cli/lib/brew.sh` finds every layer's Brewfile.
- `scripts/` holds checks: `check-secrets.sh`, `check-words.sh`, `shell-snapshot.zsh` and `test-upgrade.zsh` (runs `home/dot_local/bin/executable_upgrade` against stub tools; never test it with a real `upgrade run`). The step table, `home/private_dot_config/dotfiles/upgrade-steps`, explains its own format.
- `docs/v2-migration.md` tracks the current migration and roadmap. Update it when a step lands.

Rules:

- This repo is public. Never name an employer, client, internal host, account ID or private
  machine here, in files, file names, commit messages or the commit identity. Job-specific files
  belong in a private layer. `scripts/check-words.sh` enforces this from the words that layers
  install; never bypass the hooks with `--no-verify`.
- Never put a token, password or key in this repo. Put it in `~/.config/zsh/local.zsh`, or render
  it from 1Password with `onepasswordRead`.
- Edit files here, never the copies in `~`. Preview with `dotfiles diff`, then `dotfiles apply`.
- Per-machine answers (`work`, `gitName`, `gitEmail`, `personalHost`, `tailnetDomain`,
  `personalKeychainRef`) come from `home/.chezmoi.toml.tmpl`. Lines for work machines go inside
  `{{ if .work }}`, personal-only lines inside `{{ if not .work }}`, and lines that only need a tool
  installed use a shell check like `[[ -d ~/.cargo ]]`. Whole files only some machines get go in
  `home/.chezmoiignore`.
- Every file in `~` has one owner. Never manage a path a layer manages; layers extend the shell
  through `~/.config/zsh/work/*.zsh`.
- To prove a shell change is safe, run `scripts/shell-snapshot.zsh` before and after and diff the
  outputs. To test the CLI without touching the real config, point `DOTFILES_BASE_CONFIG` and
  `DOTFILES_LAYERS_DIR` at test copies.
