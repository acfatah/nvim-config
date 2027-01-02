# Setup runbook

How to set up this Neovim config on a new machine. Clone the repo, start
`claude` inside it, and say "set up this machine". You can also follow the
steps yourself: every command is inline.

**Goal:** when setup is done,

- Neovim starts without errors, with the plugin versions in `lazy-lock.json`.
- `nvim <folder>` opens the file tree as a sidebar, with icons.
- `<F7>` opens a floating terminal.
- The optional tools you chose work.

**Works on:** Linux and WSL, on x86_64 and arm64. The package command is for
Debian and Ubuntu; on another distribution, install the same tools with its
own package manager. Stop on any other system, macOS included: nobody has
checked these steps there.

**Not tested end to end.** Nobody has run this file from start to finish on a
fresh machine yet. If a step surprises you, see
[When something fails](#when-something-fails).

Each step starts with a check. If it passes, skip to the next step. That
makes the runbook safe to run again. Run every command from the root of this
clone.

## If you are Claude

Skip this section if you are following the steps yourself.

- **Ask before** installing software, using `sudo`, moving or overwriting
  files, or editing a shell startup file. One question can cover several of
  these when it names each one.
- **Ask which optional tools to install** after step 1, and whether the user
  commits from this clone. Skip the steps they do not need.
- **Hand over the steps marked (by hand).** Give the user the command for a
  separate terminal, wait, then run the check again. Never ask for a
  password.
- **Never see the codetime.dev token.** The user enters it in a separate
  terminal. A `!` command in Claude Code is not one, because it puts the
  token in the chat. Never print `~/.codetime/config.json`.
- **Never close a running Neovim or tmux session.** Ask the user to do it.
- **Keep a list** of what was done, skipped and left, for the
  [report](#12-report).

## What you need

| Tool | Needed | What it is for |
|---|---|---|
| Neovim 0.12 or newer | Required | The editor. Use a stable release, not nightly |
| `git`, `curl` | Required | Downloading plugins and parsers |
| `tar`, `gzip`, `unzip` | Required | Unpacking what Neovim downloads |
| C compiler, such as `gcc` | Required | Building Treesitter parsers, which color the code |
| Nerd Font | Required | Icons |
| `tree-sitter` 0.26.1 or newer | Automatic | Building parsers. Neovim installs it in step 6 |
| `rg` | Recommended | Searching text in the picker |
| `xclip` or `wl-clipboard` | Recommended | Copying between Neovim and other programs |
| `tmux` | Optional | Terminal programs that survive quitting Neovim |
| `lazygit` | Optional | `<F8>` and `<Leader>gg` |
| `glow` | Optional | `:Glow`, and `M` in the file tree |
| `mdv` | Optional | `:Mdv`. A script in [tmux-conf](https://github.com/acfatah/tmux-conf) that needs Bun; this runbook does not install it |
| `codetime`, with Node.js 20 or newer | Optional | Storing the codetime.dev token |
| `betterleaks` 2 | To commit | The secret scan before each commit |

Neovim 0.11 is too old, because the `nvim-treesitter` version in
`lazy-lock.json` requires 0.12.

## 1. Look at the machine

This only reads:

```bash
uname -sm
for tool in nvim git curl tar gzip unzip gcc rg xclip wl-copy tmux lazygit \
  glow mdv node codetime betterleaks; do
  printf '%-12s %s\n' "$tool" "$(command -v "$tool" || echo MISSING)"
done
nvim --version | head -1
ls -ld ~/.config/nvim
```

Stop here if the first line is not `Linux x86_64` or `Linux aarch64`, because
the downloads below do not cover other systems.

## 2. Install the packages (by hand)

Neovim needs these to download and build its plugins. Check. It prints
nothing when everything is there:

```bash
for tool in git curl tar gzip unzip gcc rg tmux; do
  command -v "$tool" >/dev/null || echo "missing: $tool"
done
command -v xclip >/dev/null || command -v wl-copy >/dev/null ||
  echo "missing: xclip or wl-copy"
```

Install the missing ones. `tmux` is optional; on Wayland, `wl-clipboard` can
replace `xclip`:

```bash
sudo apt update
sudo apt install git curl tar gzip unzip build-essential ripgrep xclip tmux
```

## 3. Install Neovim (by hand)

Ubuntu 24.04 packages Neovim 0.9.5, which is too old, so this installs the
official release in `/opt`. Check. It prints `ok` for a stable 0.12 or newer:

```bash
nvim --clean --headless +'lua io.write(vim.fn.has("nvim-0.12") == 1 and not vim.version().prerelease and "ok\n" or "too old, or nightly\n")' +qa
```

If it prints anything else, close every running Neovim, then run this. It
checks the download, moves an older copy in `/opt` aside, and links `nvim`
into `/usr/local/bin`:

```bash
(
  set -e
  case "$(uname -m)" in
    x86_64)
      name=nvim-linux-x86_64
      sum=c5729f72f4e1928b5a986237f6b9e0751471724734389c3d6110dab857a805a0
      ;;
    aarch64)
      name=nvim-linux-arm64
      sum=2b7008f7f7dbf794b5d9e9a21422d629b4e46df98954b67eca1e0700c21f98b8
      ;;
    *) echo "No download for $(uname -m)" >&2; exit 1 ;;
  esac
  link=/usr/local/bin/nvim
  if [ -e "$link" ] && [ ! -L "$link" ]; then
    echo "$link is not a link; move it away first" >&2
    exit 1
  fi
  dir=$(mktemp -d)
  curl -fL -o "$dir/$name.tar.gz" \
    "https://github.com/neovim/neovim/releases/download/v0.13.0/$name.tar.gz"
  echo "$sum  $dir/$name.tar.gz" | sha256sum -c -
  if [ -e "/opt/$name" ]; then
    sudo mv "/opt/$name" "/opt/$name.bak-$(date +%Y%m%d-%H%M%S)"
  fi
  sudo tar -xzf "$dir/$name.tar.gz" -C /opt --no-same-owner
  sudo ln -sfn "/opt/$name/bin/nvim" "$link"
)
```

Open a new terminal and run the check again.

## 4. Install the chosen tools

These go in `~/.local/bin`, without `sudo`. `betterleaks` is only for a clone
you commit from; the others are optional. Check. Every tool you chose must
show a path, and `betterleaks` must show version 2:

```bash
command -v lazygit glow codetime betterleaks
betterleaks --version
```

Delete the `get` lines you do not need, then run the block. It checks each
download against the project's checksums, and moves an older copy aside:

```bash
(
  set -e
  case "$(uname -m)" in
    x86_64) cpu=x86_64 bl_cpu=x64 ;;
    aarch64) cpu=arm64 bl_cpu=arm64 ;;
    *) echo "No download for $(uname -m)" >&2; exit 1 ;;
  esac
  tmp=$(mktemp -d)
  bin=~/.local/bin
  mkdir -p "$bin"
  get() { # <tool> <release URL> <archive>
    mkdir "$tmp/$1"
    cd "$tmp/$1"
    curl -fsSL -o "$3" "$2/$3"
    curl -fsSL -o checksums.txt "$2/checksums.txt"
    sha256sum -c --ignore-missing checksums.txt
    tar -xzf "$3"
    if [ -e "$bin/$1" ]; then
      mv "$bin/$1" "$bin/$1.bak-$(date +%Y%m%d-%H%M%S)"
    fi
    find . -type f -name "$1" -exec install -m 755 {} "$bin/" \;
  }
  gh=https://github.com
  get lazygit "$gh/jesseduffield/lazygit/releases/download/v0.69.0" \
    "lazygit_0.69.0_linux_$cpu.tar.gz"
  get glow "$gh/charmbracelet/glow/releases/download/v3.1.1" \
    "glow_3.1.1_Linux_$cpu.tar.gz"
  get betterleaks \
    "$gh/betterleaks/betterleaks/releases/download/v2.0.3" \
    "betterleaks_2.0.3_linux_$bl_cpu.tar.gz"
)
```

For `codetime`, with Node.js 20 or newer installed:

```bash
npm i -g codetime-cli
```

Run the check again. If a tool is in `~/.local/bin` but not found, open a new
login shell: Ubuntu adds that folder to `PATH` only when it exists at login.

## 5. Put the config in place

Neovim reads `~/.config/nvim`, which must be this clone or a link to it. Use
the main checkout, not a git worktree. Check. It prints `ok`:

```bash
if [ "$(readlink -f ~/.config/nvim)" = "$(pwd -P)" ]; then echo ok; fi
```

If it prints nothing, close every running Neovim. This moves an existing
setup to dated backups, saved sessions included, and links the clone:

```bash
(
  set -e
  stamp=$(date +%Y%m%d-%H%M%S)
  for dir in ~/.config/nvim ~/.local/share/nvim ~/.local/state/nvim \
    ~/.cache/nvim; do
    if [ -e "$dir" ] || [ -L "$dir" ]; then
      mv -v "$dir" "$dir.bak-$stamp"
    fi
  done
  mkdir -p ~/.config
  ln -sn "$(pwd -P)" ~/.config/nvim
)
```

Do not run it when this clone is itself inside one of those folders, because
it would move the clone.

## 6. Install the plugins

This installs the exact versions in `lazy-lock.json`. It is safe to repeat,
so it has no check of its own:

```bash
nvim --headless "+Lazy! restore" +qa
git status --short lazy-lock.json
```

The second command must print nothing. On a first run, the first one can end
with "Neovim exited while the following packages were installing:
tree-sitter-cli". That is expected, and the next command finishes it.

Wait for `tree-sitter` and the parsers, for up to five minutes:

```bash
nvim --headless +'lua vim.defer_fn(function()
  local want = require("astrocore").config.treesitter.ensure_installed
  local function missing()
    local have = require("nvim-treesitter").get_installed "parsers"
    return vim.tbl_filter(function(lang)
      return not vim.list_contains(have, lang)
    end, want)
  end
  local done = vim.wait(300000, function()
    return vim.fn.executable "tree-sitter" == 1 and #missing() == 0
  end, 500)
  io.write(done and "\nparsers: ok\n"
    or "\nparsers missing: " .. table.concat(missing(), " ") .. "\n")
  vim.cmd "qa!"
end, 1000)' 2>&1 | tail -1
```

It must print `parsers: ok`.

## 7. Nerd Font (by hand)

Icons show as boxes or `�` without a Nerd Font, a font with extra symbols. It
belongs on the machine that draws the terminal: on WSL that is Windows, and
over SSH it is the local machine. Check, in the terminal where you will use
Neovim. Four icons mean the font works:

```bash
printf '\uf07b \uf121 \uf013 \ue0a0\n'
```

Otherwise:

1. Download **0xProto** from https://www.nerdfonts.com/font-downloads. On
   Windows, select the `.ttf` files, right-click, and choose *Install for all
   users*.
2. Select `0xProto Nerd Font Mono` in the terminal. In Windows Terminal, use
   Settings → Defaults → Appearance → Font face.
3. For the VS Code terminal, set `"terminal.integrated.fontFamily"` to
   `"0xProto Nerd Font Mono"`.
4. Restart the terminal app and run the check again.

If no font is possible, set `icons_enabled = false` in `lua/lazy_setup.lua`.

## 8. codetime.dev token (by hand)

Optional. It sends coding time to https://codetime.dev and shows today's
minutes in the statusline. It sends absolute file paths and git remote URLs,
but no file contents.

Check, without printing the token. It prints `present`:

```bash
if [ -n "$CODETIME_TOKEN" ] || [ -s ~/.codetime/config.json ]; then
  echo present
fi
```

If it prints nothing, copy the token from
https://codetime.dev/dashboard/settings and store it. This needs the
`codetime` tool from step 4; without it, export `CODETIME_TOKEN` in your
shell instead:

```bash
codetime token set <token>
```

In Neovim, `:CodeTimeDevStatus` shows the token source and the last error.
After fixing a rejected token, run `:CodeTimeDevReload`.

## 9. Secret scan hook

Only for a clone you commit from. It blocks a commit that contains a secret,
and blocks every commit when `betterleaks` 2 is missing, so do step 4 first.
Check. It prints `.githooks`, or the full path of that folder:

```bash
git config core.hooksPath
```

If it prints nothing:

```bash
git config core.hooksPath .githooks
```

Then run the hook once. It must end with `no leaks found`:

```bash
.githooks/pre-commit
```

## 10. Session commands in Bash

Optional, Bash only. This adds the `nvim:session:*` commands listed in the
[README](README.md#sessions). Check. It prints the line that loads them:

```bash
grep -n nvim-sessions.bash ~/.bashrc ~/.bash_aliases
```

If not, add this to `~/.bash_aliases` when `~/.bashrc` loads that file, and
otherwise to `~/.bashrc`:

```bash
if [ -f ~/.config/nvim/shell/nvim-sessions.bash ]; then
    . ~/.config/nvim/shell/nvim-sessions.bash
fi
```

Bash splits words at `:`, so Tab completes session names but not the command
names. `COMP_WORDBREAKS=${COMP_WORDBREAKS//:/}` turns that on, but stops
completion after a colon everywhere, as in `PATH=/usr/bin:/usr/loc`. Add it
only if you want that.

## 11. Final check

Run every part, even if you skipped all the steps. Each one proves a line of
the goal.

Load the config and every delayed plugin. It must print no error:

```bash
nvim --headless +'lua vim.defer_fn(function()
  vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
  vim.defer_fn(function()
    print(vim.fn.execute("messages"))
    vim.cmd "qa!"
  end, 1500)
end, 1000)'
```

Open a folder. It must print the path of this clone, not `/tmp`:

```bash
repo=$(pwd -P)
(cd /tmp && nvim --headless "$repo" \
  +'lua vim.defer_fn(function() print(vim.fn.getcwd()); vim.cmd("qa!") end, 1500)')
```

**By hand,** in a new terminal:

1. `nvim <project folder>`: the tree opens as a sidebar, with icons.
2. Open a file: the tree stays open.
3. `<F7>`: a floating terminal opens.
4. `<F8>`: lazygit opens, if you installed it.
5. `:Glow README.md`: the file shows with styled headings, if you installed
   `glow`.
6. `:checkhealth`: no errors for the tools you use.

## 12. Report

Claude ends with this; you can use it as a checklist.

- **Goal:** met, or which lines of it are not.
- **Done:** what was installed, linked or changed, and where backups are.
- **Skipped:** steps that already passed, and options that were declined.
- **Left:** steps still to do by hand.
- **Problems in this runbook:** what was wrong, with a suggested edit.

## When something fails

Find the cause on this machine before trying the next command:

1. **Read the whole error,** then rerun the smallest command that shows it.
2. **Look at the real state:** which copy of a tool runs (`command -v`), its
   version, and where a link points (`readlink -f`).
3. **Read the source** in this repo, or the tool's `--help` and current docs.
4. **Try one cause at a time,** and undo a change that did not help.
5. **Keep the safeguards.** Do not weaken a check, skip a checksum or bypass
   the commit hook to get past a failure. The rules on asking first still
   apply.
6. **Stop after two failed attempts.** Claude asks the user, and says what it
   tried, what it saw, and what it thinks is wrong.

| Symptom | Likely cause and fix |
|---|---|
| `Neovim exited while the following packages were installing` | Neovim quit before Mason, its tool installer, was done. Run the second command of step 6 |
| `this hook needs Betterleaks v2` | Version 1 comes first on `PATH`. Repeat step 4, then check `command -v betterleaks` |
| `betterleaks is not installed` on every commit | The hook is on, but the tool is missing or not on `PATH`. Repeat step 4 |
| `nvim` is still the old version | Another copy comes first on `PATH`. `type -a nvim` lists them all |
| Icons overlap | The font is not the Mono variant. Select `0xProto Nerd Font Mono` |
| Icons are still boxes in Windows Terminal | The profile has its own font and ignores Defaults, or `wsl` was started from a PowerShell tab, which uses PowerShell's font |
