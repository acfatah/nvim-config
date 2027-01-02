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

```shell
git clone https://github.com/acfatah/nvim-config
cd nvim-config
```

Then follow [SETUP.md](SETUP.md). With
[Claude Code](https://claude.com/claude-code), start `claude` inside the clone
and say "set up this machine". You can also run its steps by hand. It backs up
an existing Neovim setup before linking this one.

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
[loading them](SETUP.md#10-session-commands-in-bash):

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

It needs Betterleaks v2. In `SETUP.md`,
[step 4](SETUP.md#4-install-the-chosen-tools) installs it and
[step 9](SETUP.md#9-secret-scan-hook) turns the hook on. Optionally, scan the
whole history once, since the hook only sees new commits:

```shell
betterleaks git --redact .
```

- **Off in a fresh clone:** git never enables hooks from a cloned repo on
  its own, so the scan does nothing until you turn it on.
- **A missing binary, or v1, blocks every commit,** so the scan can't be
  skipped by accident. `git commit --no-verify` skips it on purpose.
- **The hook never contacts a provider.** In v2, `-v` means "validate" and
  sends a found secret to its provider's API, so leave it out of a scan.
- **False positives:** add a `betterleaks:allow` comment on the line, or run
  `betterleaks fingerprint` and add its output to `.betterleaksignore`.
  Fingerprints from v1 do not work.
