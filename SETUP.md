# Machine setup

A runbook for Claude: set up this Neovim config on a machine from this clone.
The user clones the repo, starts `claude` inside it, and says "set up this
machine". The repo `CLAUDE.md` points here.

## Rules

- **Check first.** Each step starts with a check. Skip the step when the
  check already passes, so this runbook is safe to run again.
- **Ask before** installing software, using `sudo`, moving an existing
  config, or editing a shell startup file.
- **Never see the token.** The user sets the codetime.dev token in their own
  terminal. Do not ask for it in the chat, and do not print
  `~/.codetime/config.json`.
- **Finish with a report:** what is done, what was skipped, and what is left
  for the user.

Run every command from the root of this clone.

## 1. Check the tools

```bash
for tool in nvim git curl gcc tree-sitter rg tmux lazygit glow codetime \
  betterleaks; do
  printf '%-12s %s\n' "$tool" "$(command -v "$tool" || echo MISSING)"
done
nvim --version | head -1
```

| Tool | Needed for |
|---|---|
| `nvim`, `git` | Required. Neovim 0.11 or newer, stable, not nightly |
| `curl` | Downloads, and sending coding time |
| `gcc`, `tree-sitter` | Building Treesitter parsers |
| `rg` | Searching text in the picker |
| `tmux` | Optional: terminal programs that survive quitting Neovim |
| `lazygit` | Optional: `<F8>` and `<Leader>gg` |
| `glow` | Optional: `:Glow`, and `M` in Neo-tree |
| `codetime` | Optional: storing the codetime.dev token (step 5) |
| `betterleaks` | Only to commit from this clone (step 6) |

Show the user what is missing, and ask which tools to install. Mason can
install `tree-sitter` inside Neovim, where this check does not see it.

## 2. Put the config in place

Neovim reads `~/.config/nvim`, which must be this clone or a link to it:

```bash
pwd -P
readlink -f ~/.config/nvim
ls -ld ~/.config/nvim
```

- **Same path:** nothing to do.
- **`ls` finds nothing:** link the clone.

  ```bash
  mkdir -p ~/.config
  ln -s "$(pwd -P)" ~/.config/nvim
  ```

- **Something else is there:** ask the user, then move the old setup away as
  shown in the [README](README.md#installation), and link the clone. Stop if
  a `.bak` target already exists, because `mv` would move the folder into it.

## 3. Install the plugins

Install the exact versions in `lazy-lock.json`:

```bash
nvim --headless "+Lazy! restore" +qa
git status --short lazy-lock.json
```

The second command must print nothing. Then load the config once:

```bash
nvim --headless +'lua vim.defer_fn(function()
  vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
  vim.defer_fn(function()
    print(vim.fn.execute("messages"))
    vim.cmd "qa!"
  end, 1500)
end, 1000)'
```

Expect no errors. Treesitter parsers can keep installing during the first
normal start.

## 4. Nerd Font (the user does this)

Icons show as boxes or `�` without a Nerd Font. The font belongs on the
machine that draws the terminal: on WSL that is Windows, and over SSH it is
the local machine. Ask the user to run this in the terminal where they will
use Neovim:

```bash
printf '\uf07b \uf121 \uf013 \ue0a0\n'
```

Four icons mean the font works. Otherwise, give the user these steps:

1. Download **0xProto** from https://www.nerdfonts.com/font-downloads. On
   Windows, select the `.ttf` files, right-click, and choose *Install for all
   users*.
2. Select `0xProto Nerd Font Mono` in the terminal. In Windows Terminal, use
   Settings → Defaults → Appearance → Font face.
3. For the VS Code terminal, set `"terminal.integrated.fontFamily"` to
   `"0xProto Nerd Font Mono"`.
4. Restart the terminal app and run the check again.

If it still fails:

- **Use the Mono variant.** The others draw icons wider than one cell, so
  they overlap.
- **Check the profile.** A Windows Terminal profile with its own font ignores
  Defaults, and `wsl` started from a PowerShell tab uses PowerShell's font.
- **No font possible:** set `icons_enabled = false` in `lua/lazy_setup.lua`.

## 5. codetime.dev token (the user does this)

Optional. It sends coding time to https://codetime.dev and shows today's
minutes in the statusline. Tell the user that it sends absolute file paths
and git remote URLs, but no file contents.

Check for a token without printing it:

```bash
[ -n "$CODETIME_TOKEN" ] || [ -s ~/.codetime/config.json ] && echo present
```

If it prints nothing, install the CLI with `npm i -g codetime-cli`. Then ask
the user to copy the token from https://codetime.dev/dashboard/settings and
run this in a **separate terminal**, not with `!` in Claude, which would put
the token in the chat:

```bash
codetime token set <token>
```

In Neovim, `:CodeTimeDevStatus` shows the token source and the last error.
After fixing a rejected token, run `:CodeTimeDevReload`.

## 6. Secret scan hook

Only for a clone the user commits from. Install `betterleaks` first, as
described in the [README](README.md#secret-scanning), because the hook blocks
every commit without it:

```bash
command -v betterleaks && git config core.hooksPath .githooks
git config core.hooksPath
```

## 7. Session commands in Bash

Optional, Bash only. This adds the `nvim:session:*` commands listed in the
[README](README.md#sessions). Check whether they are already loaded:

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
only if the user wants it.

## 8. Final check

Check that `nvim <dir>` changes the working directory. This must print the
path of this clone, not `/tmp`:

```bash
repo=$(pwd -P)
(cd /tmp && nvim --headless "$repo" \
  +'lua vim.defer_fn(function() print(vim.fn.getcwd()); vim.cmd("qa!") end, 1500)')
```

Then ask the user to open a new terminal and try:

1. `nvim <project folder>`: the tree opens as a sidebar, with icons.
2. Open a file: the tree stays open.
3. `<F7>`: a floating terminal opens.
4. `<F8>`: lazygit opens, if it is installed.
5. `:checkhealth`: no errors for the tools they use.
