# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with
code in this repository.

Personal AstroNvim v6 config (`~/.config/nvim`), plugins managed by
lazy.nvim. Remote: https://github.com/acfatah/nvim-config (`origin`).
`SETUP.md` has the install steps; there is no separate AstroNvim install,
because lazy.nvim fetches AstroNvim on first start.

**Setting up a machine:** when the user says "set up this machine", follow
the runbook in `SETUP.md`. Update it in the same change as any setup
requirement, such as a new tool or a higher minimum version.

## Commands

No build or test suite. Verify changes by running Neovim headless against
the real config:

```bash
# install / sync plugins to lazy-lock.json
nvim --headless "+Lazy! install" +qa
nvim --headless "+Lazy! restore" +qa        # match lockfile exactly

# smoke test: load config, fire VeryLazy, check messages + statusline
nvim --headless +'lua vim.defer_fn(function()
  vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
  vim.defer_fn(function()
    print(vim.fn.execute("messages"))
    print(vim.api.nvim_eval_statusline(vim.o.statusline, {}).str)
    vim.cmd "qa!"
  end, 1500)
end, 1000)'

# format / lint (configured, not installed on this machine)
stylua lua/ init.lua
selene lua/
```

- `VeryLazy` never fires in headless mode (no UI); trigger it manually as
  above or plugins with `event = "VeryLazy"` stay unloaded.
- Keymaps: check with `vim.fn.maparg("<Space>e", "n", false, true)`.
- Style (`.stylua.toml`): 2 spaces, 120 cols, double quotes, no call
  parentheses for single string/table args (`require "x"`).

## Architecture

Load order: `init.lua` bootstraps lazy.nvim → `lua/lazy_setup.lua` imports
`astronvim.plugins` (AstroNvim v6, pinned `version = "^6"`), then
`community` (astrocommunity), then `plugins` (every file in
`lua/plugins/`) → `lua/polish.lua` last.

**Template stubs are inert.** `lua/community.lua`, `lua/polish.lua` and
`lua/plugins/{astrocore,astrolsp,astroui,mason,none-ls,treesitter,user}.lua`
start with `if true then return {} end`; edits there do nothing until that
line is removed. Active custom files:

| File | Purpose |
|---|---|
| `plugins/neo-tree.lua` | cd into `nvim <dir>` arg, with the tree as a sidebar that stays open (`hijack_netrw_behavior`); `__git_ps1` flags on repo roots; `/` live-filters visible rows (`filter_visible`, uses neo-tree internals), `g/` is the default recursive filter; `<Leader>c`/`<Leader>C` on the last file focus and widen the tree (`close_buffer`), and never quit Neovim over listed buffers missing from the tabline (`unlist_strays`); tracks neo-tree `main` |
| `plugins/diffview.lua` | diffview.nvim + `<Leader>gD/gh/gH/gm` |
| `plugins/codetime-dev.lua` | codetime.dev dashboard client (acfatah) + heirline statusline item |
| `plugins/toggleterm.lua` | terminals open floating by default (`direction = "float"`); `<F8>` toggles lazygit; `<F7>` in lazygit and `<F8>` in a terminal switch between the two; `Shift+F7` (`<F19>`) picks a plain terminal from a list; `<F12>` in a floating terminal toggles fullscreen; `shell` comes from `tmux_term.lua` |
| `tmux_term.lua` (in `lua/`) | outside tmux, runs each plain terminal in its own tmux session, `nvim@<session or path>-<id>`, so programs survive quitting Neovim; `<Leader>uT` or `vim.g.tmux_terminals = false` turns it off |
| `plugins/resession.lua` | autosaves the current session every 60 seconds and on quit; its `VimLeavePre` save goes first in `resession_auto_save`, because AstroNvim's own quit save switches the current session; opens Neo-tree on `ResessionLoadPost`, because sessions never save its window |
| `resession/extensions/terminals.lua` (in `lua/`) | saves terminals with a session; reattaches the tmux ones on load |
| `plugins/marks.lua` | swaps `'` and `` ` `` (n/x/o): `'` jumps to the exact mark position |

`shell/nvim-sessions.bash` is not Lua and Neovim never loads it: it holds
the `nvim:session:*` Bash commands, which the user's shell sources. It
reads resession's `session` and `dirsession` folders directly, so it
depends on resession's file naming (`/` and `:` become `_`). Lint it with
`shellcheck`.

**Extending AstroNvim, not replacing it.** Keymaps and autocmds go through
an `AstroNvim/astrocore` entry in the plugin's `specs` (`opts.mappings`,
`opts.autocmds`), keeping them next to the plugin they belong to. Plugin
`opts` merge over AstroNvim's defaults; use `opts = function(_, opts)` and
mutate when list fields matter, because lazy's table merge replaces lists
by index. AstroNvim's own plugin specs live in
`~/.local/share/nvim/lazy/AstroNvim/lua/astronvim/plugins/` — read them
before overriding (e.g. gitsigns keymaps, neo-tree source selector, heirline
statusline).

**Cross-file couplings:**

- Statusline item (`plugins/codetime-dev.lua`) is inserted at
  `#opts.statusline - 4`, which assumes AstroNvim v6's tail
  `fill, lsp, virtual_env, treesitter, nav, mode`. It shows
  `codetime_dev.format_today()`, empty until the first dashboard fetch.
- Neo-tree repo-root flags wrap the filesystem `name` component
  (`opts.filesystem.components.name`); flags are a single chunk because
  neo-tree's container pads a space between adjacent chunks. Neo-tree's
  `git_event` misses repos nested under a non-git root, hence the extra
  `FocusGained/BufWritePost/TermClose/ShellCmdPost` refresh autocmd.
- neo-tree has `version = false` until a release includes upstream
  `162f9b9` (E95 stale-tab render fix); remove it then.
- Heirline's winbar is free for unlisted buffers, but Neo-tree's winbar is
  taken by its source selector tabs.
- `tmux_term.lua` sets `tmux_base` on toggleterm's terminal objects, and
  `resession/extensions/terminals.lua` saves and restores it; a terminal
  without it is a plain shell or a command.
- `glow-style.json` (repo root) is the style for the `:Glow [file]`
  command in `init.lua`, which runs `glow -p -s <stdpath("config")>/...`
  in a snacks terminal; neo-tree's `M` mapping calls it on the file under
  the cursor. It needs the `glow` binary on `PATH`. The file is also the
  reference for the user's global Claude chat heading style (h2 `█ ` plus
  a 75-char `─` rule, h3 `▌ `), so keep both in step when changing
  heading prefixes or suffixes.

**Owned plugin** (edit upstream, not here): `acfatah/codetime-dev.nvim`
(`~/personal/codetime-dev.nvim`). The codetime.dev token lives in
`~/.codetime/config.json` or `$CODETIME_TOKEN`, never in this repo.

## Conventions

- Commit `lazy-lock.json` with any plugin add/update.
- Explain a customization in comments in its own file. Update `README.md`
  when its usage notes change, and `SETUP.md` when a machine needs a new
  tool or step. Never copy a plugin file's code into the docs.
- `plans/` is local-only (excluded via `.git/info/exclude`).
- **Secret scanning:** `.githooks/pre-commit` pipes the staged diff into
  Betterleaks (v2 CLI: `betterleaks stdin --git-diff --redact`) and fails
  closed when the binary is missing or is v1. It runs only after
  `git config core.hooksPath .githooks`. Lint it with
  `shellcheck .githooks/pre-commit`; scan the full history with
  `betterleaks git --redact .`, never with `-v`, which in v2 sends found
  secrets to their provider's API. Never bypass it with `--no-verify`; fix
  the finding, or allow-list a false positive in `.betterleaksignore` with
  a reason.
