# nvim-config

<p>
  <a href="./LICENSE">
    <img
      alt="License"
      src="https://img.shields.io/github/license/acfatah/nvim-config?style=flat-square"
    ></a>
  <a href="https://github.com/acfatah/nvim-config/commits/main">
    <img
      alt="Last commit"
      src="https://img.shields.io/github/last-commit/acfatah/nvim-config?display_timestamp=committer&style=flat-square"
    ></a>
</p>

Personal [AstroNvim](https://github.com/AstroNvim/AstroNvim) v6+ config.
Each file in `lua/plugins/` explains its own customization in comments.

## Installation

With [Claude Code](https://claude.com/claude-code), clone the repo, start
`claude` inside it, and say "set up this machine". It follows
[SETUP.md](SETUP.md). To do it by hand:

#### Make a backup of your current nvim and shared folder

```shell
mv ~/.config/nvim ~/.config/nvim.bak
mv ~/.local/share/nvim ~/.local/share/nvim.bak
mv ~/.local/state/nvim ~/.local/state/nvim.bak
mv ~/.cache/nvim ~/.cache/nvim.bak
```

#### Clone the repository

```shell
git clone https://github.com/acfatah/nvim-config ~/.config/nvim
```

#### Start Neovim

```shell
nvim
```

#### After cloning (other machines)

- Install a Nerd Font on the host terminal (see
  [SETUP.md](SETUP.md#4-nerd-font-the-user-does-this)).
- codetime.dev token: `codetime token set <token>` or export
  `CODETIME_TOKEN`. It is never stored in this repo.
- Plugin versions are pinned by `lazy-lock.json`; run `:Lazy restore` to
  match them exactly.
- Optional: install `tmux` to keep terminal programs running after you quit
  Neovim (see below).

## Terminals in tmux

With [tmux](https://github.com/tmux/tmux) installed (tested with 3.4), each
plain terminal (`<F7>`) runs in its own tmux session, so its programs keep
running after you quit Neovim. Loading the Neovim session reattaches them.

- **Names:** `nvim@<session>-<id>`, such as `nvim@vue-ui-1`, or the folder's
  path from home when no named session is loaded.
- **Attach from any shell:** `tmux attach -t '=nvim@vue-ui-1'`.
- **Clean up:** type `exit` in the terminal, or run
  `tmux kill-session -t '=nvim@vue-ui-1'`. The sessions stay until then.
- **Turn it off:** `<Leader>uT` toggles it for new terminals. Set
  `vim.g.tmux_terminals = false` in `init.lua` to start with it off.
- **Plain shells instead:** when Neovim itself runs inside tmux, or tmux is
  not installed.
- **Scrolling:** use the mouse wheel or tmux copy mode, because Neovim's
  terminal buffer holds only the visible screen.
- **Leftover sessions are reused:** a new terminal attaches to an existing
  tmux session of the same name, in its old folder.
- **Load and save sessions with tmux on.** With it off, hidden terminals do
  not come back, and saving drops the tmux names of the others.

## Sessions

After you load or save a session, it autosaves every 60 seconds and on quit,
terminals included. Each save overwrites the stored layout. These Bash
commands open sessions from the shell, after
[loading them](SETUP.md#7-session-commands-in-bash):

| Command | Effect |
|---|---|
| `nvim:session:open [name]` | Opens a named session, or shows a picker |
| `nvim:session:last` | Opens the session autosaved on the last quit |
| `nvim:session:here` | Opens the session saved for the current folder |
| `nvim:session:list` | Prints the named sessions |

`E344: Can't find directory` means the session's project folder was moved or
deleted. Restore the folder, or delete the session with `<Leader>Sd`
(`<Leader>SD` for a folder's session).

## Git

Neo-tree adds these flags to the root folder of each repo or worktree:

| Flag | Meaning |
|---|---|
| `*` | Unstaged changes, or a merge conflict |
| `+` | Staged changes |
| `$` | A stash exists |
| `%` | Untracked files |

- **New repos:** after `git init` in a folder the tree already showed,
  restart Neovim to get its flags.
- **Diffview uses the working directory's repo,** not the current file's. If
  that is not a git repo, `:cd` into one before `<Leader>gD` or `<Leader>gm`.
- **Close Diffview with the key that opened it,** such as `<Leader>gD`.
  `:tabclose` leaves its state behind.
- **Review base:** `<Leader>gm` compares with `origin/HEAD`, or else with
  `origin/main`, `origin/master`, `main` or `master`. If it picks the wrong
  branch, run `git remote set-head origin -a`.

## Secret scanning

Only needed in a clone you commit from. A pre-commit hook runs
[Betterleaks](https://github.com/betterleaks/betterleaks) on the staged
changes and blocks the commit when it finds a secret, printing the finding
with the secret redacted.

1. Install Betterleaks: download the archive for your platform from its
   [releases page](https://github.com/betterleaks/betterleaks/releases),
   check it against `checksums.txt`, and put the `betterleaks` binary on
   `PATH`, for example in `~/.local/bin`.

2. Point git at the tracked hooks, once per clone:

   ```shell
   git config core.hooksPath .githooks
   ```

3. Optionally, scan the whole history once, since the hook only sees new
   commits:

   ```shell
   betterleaks git --redact -v .
   ```

- **Off in a fresh clone:** git never enables hooks from a cloned repo on
  its own, so the scan does nothing until step 2.
- **Missing binary blocks every commit,** so the scan can't be skipped by
  accident. `git commit --no-verify` skips it on purpose.
- **False positives:** add a `betterleaks:allow` comment on the line, or
  add the finding's fingerprint to `.betterleaksignore`.
