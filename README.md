# nvim-config

Personal [AstroNvim](https://github.com/AstroNvim/AstroNvim) v6+ config.
What is customized and why: [docs/SETUP.md](docs/SETUP.md).

## 🛠️ Installation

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

- Install a Nerd Font on the host terminal (see docs/SETUP.md step 0).
- codetime.dev token: `codetime token set <token>` or export
  `CODETIME_TOKEN`. It is never stored in this repo.
- Plugin versions are pinned by `lazy-lock.json`; run `:Lazy restore` to
  match them exactly.

## 🔒 Secret scanning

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
