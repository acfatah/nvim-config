# Neovim setup: Neo-tree, git tools, coding time (AstroNvim)

> Everything below is already in this repo (`acfatah/nvim-config`); after
> cloning to `~/.config/nvim` only the machine-level steps are needed:
> Nerd Font (step 0) and the codetime.dev token. The file snippets
> document what each plugin file does.

How to make Neo-tree open at the directory you launched Neovim with
(`nvim <dir>`), and show `__git_ps1`-style flags (`*+$%`) on git
repo/worktree root folders. The tree opens as a sidebar and stays open when
you open a file. `<Space>e` keeps AstroNvim's default: toggle the tree at
the cwd and highlight the currently open file.

## Problem

- `nvim ~/some/project/` does **not** change Neovim's cwd. The cwd stays at
  wherever the shell was (e.g. `~`).
- AstroNvim's default `<Leader>e` is plain `Neotree toggle`, which opens at the
  cwd, so the tree shows `~` instead of the project.
- AstroNvim's rooter has `autochdir = false` by default, so it does not fix
  this either.

## Prerequisites

- AstroNvim (v5+) config at `~/.config/nvim`, using lazy.nvim.
- `neo-tree.nvim` installed (bundled with AstroNvim).
- User plugin specs loaded from `~/.config/nvim/lua/plugins/` (AstroNvim
  template default).
- A Nerd Font set in the terminal (see step 0).

## Steps

### 0. Install a Nerd Font (WSL / Windows Terminal)

AstroNvim, Neo-tree and the dashboard use Nerd Font icons. Without one, the
icons render as `�` or boxes.

1. Install a Nerd Font on **Windows** (not inside WSL; Windows renders the
   text). Download one from https://www.nerdfonts.com/font-downloads
   (this setup uses **0xProto**), or:

   ```powershell
   winget install DEVCOM.JetBrainsMonoNerdFont
   ```

   Right-click the `.ttf` files → *Install for all users*.

2. Windows Terminal → Settings → **Defaults** → Appearance → Font face →
   `0xProto Nerd Font Mono`. Setting it on Defaults makes every profile
   inherit it. Or edit `settings.json`:

   ```json
   "profiles": {
       "defaults": {
           "font": { "face": "0xProto Nerd Font Mono" }
       }
   }
   ```

   Remove any per-profile `"font": { "face": ... }` override (e.g.
   `Kode Mono`), or the profile keeps using that font.

3. VS Code integrated terminal, if used: add
   `"terminal.integrated.fontFamily": "0xProto Nerd Font Mono"` to settings.

4. Fully restart the terminal app, then test in the tab you run nvim from:

   ```bash
   printf '   \n'
   ```

   All four should show icons, not `�` or boxes.

Font gotchas:

- Use the **Mono** variant. Plain and *Propo* variants draw icons wider than
  one cell, so they overlap or misalign.
- The profile you actually open matters. Starting `wsl` from a PowerShell
  tab uses the PowerShell profile's font, not the WSL profile's.
- No font available? Set `icons_enabled = false` in
  `~/.config/nvim/lua/lazy_setup.lua` to switch AstroNvim to text-only.

### 1. Create the override file

Create `~/.config/nvim/lua/plugins/neo-tree.lua`:

```lua
-- per-repo-root cache: { flags = "*+$%", time = ms, running = bool }
local git_summary = {}
-- per-directory cache: path -> has .git (dir or worktree file)
local repo_roots = {}

-- flag order mirrors __git_ps1 (SHOWDIRTYSTATE/UNTRACKEDFILES/STASHSTATE);
-- first match colors name + flags; stash alone is not uncommitted work
local flag_hl = {
  { "*", "NeoTreeGitModified" },
  { "+", "NeoTreeGitStaged" },
  { "%", "NeoTreeGitUntracked" },
}

local function parse_git_flags(stdout)
  local w, i, s, u = "", "", "", ""
  for line in stdout:gmatch "[^\n]+" do
    if line:match "^# stash " then
      s = "$"
    elseif line:sub(1, 1) == "?" then
      u = "%"
    elseif line:match "^[12u] " then
      if line:sub(3, 3) ~= "." then i = "+" end
      if line:sub(4, 4) ~= "." then w = "*" end
    end
  end
  return w .. i .. s .. u
end

local function refresh_git_summary(root, force)
  local entry = git_summary[root] or {}
  git_summary[root] = entry
  if entry.running then return end
  if not force and entry.time and vim.uv.now() - entry.time < 1000 then return end
  entry.running = true
  vim.system(
    { "git", "-C", root, "status", "--porcelain=v2", "--show-stash" },
    { text = true },
    function(res)
      local flags = res.code == 0 and parse_git_flags(res.stdout) or ""
      vim.schedule(function()
        local changed = entry.flags ~= flags
        entry.flags, entry.time, entry.running = flags, vim.uv.now(), false
        if changed then require("neo-tree.sources.manager").redraw "filesystem" end
      end)
    end
  )
end

local function is_repo_root(path)
  if repo_roots[path] == nil then repo_roots[path] = vim.uv.fs_stat(path .. "/.git") ~= nil end
  return repo_roots[path]
end

local function refresh_all_git_summaries()
  for root in pairs(git_summary) do
    refresh_git_summary(root, true)
  end
end

-- name component + inline git flags on repo/worktree root directories
local function name_with_git_flags(config, node, state)
  local result = require("neo-tree.sources.filesystem.components").name(config, node, state)
  if node.type ~= "directory" or not is_repo_root(node.path) then return result end

  refresh_git_summary(node.path)
  local flags = (git_summary[node.path] or {}).flags or ""
  if flags == "" then return result end

  local hl = "NeoTreeDimText"
  for _, pair in ipairs(flag_hl) do
    if flags:find(pair[1], 1, true) then
      hl = pair[2]
      result.highlight = hl
      break
    end
  end
  -- one chunk: neo-tree's container pads a space between adjacent chunks
  return { result, { text = flags, highlight = hl } }
end

local match_ns = vim.api.nvim_create_namespace "neotree_filter_visible"

-- smart case, like `g/`: a capital letter in `query` makes it case-sensitive
local function fold_case(text, query) return query:find "%u" and text or text:lower() end

-- mark every `query` match inside the names drawn in the tree
local function highlight_matches(state, query)
  vim.api.nvim_buf_clear_namespace(state.bufnr, match_ns, 0, -1)
  if query == "" then return end
  for row, line in ipairs(vim.api.nvim_buf_get_lines(state.bufnr, 0, -1, false)) do
    local node = state.tree:get_node(row)
    if node and node:get_depth() > 1 then
      -- a narrow sidebar cuts long names, so look for the longest drawn part
      local len, offset = #node.name, nil
      while len > 0 do
        offset = line:find(node.name:sub(1, len), 1, true)
        if offset then break end
        len = len - 1
      end
      local drawn = fold_case(node.name:sub(1, len), query)
      local from, to = drawn:find(query, 1, true)
      while from do
        vim.api.nvim_buf_set_extmark(state.bufnr, match_ns, row - 1, offset + from - 2, {
          end_col = offset + to - 1,
          hl_group = "Search",
          priority = 5000, -- above neo-tree's own name colors
        })
        from, to = drawn:find(query, to + 1, true)
      end
    end
  end
end

-- `/` in the tree: hide rows that don't match as you type. Works on the rows
-- already shown, so closed folders are never searched (neo-tree's own filter,
-- on `g/`, rescans the disk)
local function filter_visible(state)
  local Input = require "nui.input"
  local popups = require "neo-tree.ui.popups"
  local renderer = require "neo-tree.ui.renderer"
  local winid = vim.api.nvim_get_current_win()
  local original = state.tree

  -- redraw the tree with only the visible rows whose name contains `query`
  local function show(query)
    local tree = vim.deepcopy(original)
    local first
    local function prune(node)
      local matches = fold_case(node.name, query):find(query, 1, true) ~= nil
      if matches and not first then first = node:get_id() end
      local keep = matches
      if node:is_expanded() then
        for _, child in ipairs(tree:get_nodes(node:get_id())) do
          if prune(child) then keep = true end
        end
      end
      if not keep then tree:remove_node(node:get_id()) end
      return keep
    end
    if query ~= "" then
      for _, root in ipairs(tree:get_nodes()) do
        for _, child in ipairs(tree:get_nodes(root:get_id())) do
          prune(child)
        end
      end
    end
    state.tree = tree
    renderer.redraw(state)
    highlight_matches(state, query)
    if first then renderer.focus_node(state, first, true) end
  end

  -- bring every row back, with the cursor on the selected one
  local function restore()
    local node = state.tree:get_node()
    state.tree = original
    renderer.redraw(state)
    highlight_matches(state, "")
    if node then renderer.focus_node(state, node:get_id()) end
    return node
  end

  local width = vim.api.nvim_win_get_width(winid) - 2
  local last_value = ""
  local input = Input(
    popups.popup_options("Filter visible:", width, {
      relative = "win",
      winid = winid,
      position = { row = vim.api.nvim_win_get_height(winid) - 3, col = 0 },
      size = width,
    }),
    {
      prompt = " ",
      on_change = function(value)
        -- Enter also fires this, with the same text; filtering again would move
        -- the selection back to the first match
        if value == last_value then return end
        last_value = value
        vim.schedule(function()
          if state.filtering_visible then show(value) end
        end)
      end,
      on_close = function()
        state.filtering_visible = false
        restore()
      end,
      on_submit = function()
        state.filtering_visible = false
        local node = restore()
        -- an open folder stays open: `open` would close it
        if node and not node:is_expanded() then state.commands.open(state) end
      end,
    }
  )
  state.filtering_visible = true
  input:mount()
  local function move(step)
    return function() renderer.focus_node(state, nil, true, step, 3) end
  end
  for _, key in ipairs { "<Down>", "<C-n>" } do input:map("i", key, move(1)) end
  for _, key in ipairs { "<Up>", "<C-p>" } do input:map("i", key, move(-1)) end
  input:map("i", "<Esc>", function() input:unmount() end)
  input:on("BufLeave", function() input:unmount() end, { once = true })
end

local function is_blank(buf)
  local bo = vim.bo[buf]
  return vim.api.nvim_buf_get_name(buf) == "" and bo.buftype == "" and not bo.modified
end

-- non-floating windows of the current tab, without the tree
local function editor_wins()
  return vim.tbl_filter(function(win)
    local buf = vim.api.nvim_win_get_buf(win)
    return vim.api.nvim_win_get_config(win).relative == "" and vim.bo[buf].filetype ~= "neo-tree"
  end, vim.api.nvim_tabpage_list_wins(0))
end

-- once a file is shown: restore the width of a widened tree, and delete the
-- empty buffer as soon as no window shows it
local function on_next_file(blank, tree_win, width)
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = vim.api.nvim_create_augroup("neotree_after_last_close", { clear = true }),
    desc = "Restore Neo-tree width and drop the empty buffer",
    callback = function()
      if tree_win and not vim.api.nvim_win_is_valid(tree_win) then tree_win = nil end
      if tree_win and vim.api.nvim_win_get_tabpage(tree_win) == vim.api.nvim_get_current_tabpage() then
        for _, win in ipairs(editor_wins()) do
          if not is_blank(vim.api.nvim_win_get_buf(win)) then
            vim.api.nvim_win_set_width(tree_win, width)
            tree_win = nil
            break
          end
        end
      end

      -- `:edit` reuses the empty buffer for the file, so it may be gone already
      local unused = vim.api.nvim_buf_is_valid(blank) and is_blank(blank)
      if unused and #vim.fn.win_findbuf(blank) > 0 then return end
      if unused then
        vim.schedule(function()
          if vim.api.nvim_buf_is_valid(blank) and is_blank(blank) and #vim.fn.win_findbuf(blank) == 0 then
            vim.api.nvim_buf_delete(blank, {})
          end
        end)
      end
      return tree_win == nil
    end,
  })
end

-- without autocmds, which would add the buffers to the tabline
local function set_listed(bufs, listed)
  local eventignore = vim.o.eventignore
  vim.o.eventignore = "all"
  for _, buf in ipairs(bufs) do
    if vim.api.nvim_buf_is_valid(buf) then vim.bo[buf].buflisted = listed end
  end
  vim.o.eventignore = eventignore
end

-- `:bdelete` empties the window of the last listed buffer, but closes it while
-- others are listed; with only the tree left, Neovim then quits. A loaded
-- session can list buffers missing from the tabline (old terminals), so unlist
-- them while the last file closes. Returns the buffers to list again
local function unlist_strays()
  local bufs = vim.t.bufs or {}
  if #bufs > 1 or #vim.api.nvim_list_tabpages() > 1 then return {} end
  local current = vim.api.nvim_get_current_buf()
  local strays = vim.tbl_filter(
    function(buf) return vim.bo[buf].buflisted and buf ~= current and not vim.tbl_contains(bufs, buf) end,
    vim.api.nvim_list_bufs()
  )
  set_listed(strays, false)
  return strays
end

-- close the buffer; after the last file, focus the tree and widen it
local function close_buffer(force)
  local was_listed = vim.bo.buflisted
  local hidden = was_listed and unlist_strays() or {}
  require("astrocore.buffer").close(0, force)
  set_listed(hidden, true)
  if not was_listed or not is_blank(0) or not vim.iter(vim.t.bufs):all(is_blank) then return end
  local blank = vim.api.nvim_get_current_buf()
  vim.cmd.Neotree "focus"
  local tree_win, width
  if vim.bo.filetype == "neo-tree" and #editor_wins() == 1 then
    tree_win = vim.api.nvim_get_current_win()
    width = vim.api.nvim_win_get_width(tree_win)
    vim.api.nvim_win_set_width(tree_win, vim.o.columns)
  end
  on_next_file(blank, tree_win, width)
end

-- read at startup, before `cd_to_dir_arg` makes a relative argument stale
local opened_on_dir = vim.fn.argc() > 0 and vim.fn.isdirectory(vim.fn.argv(0)) == 1

return {
  "nvim-neo-tree/neo-tree.nvim",
  -- track main until a release ships 162f9b9 (E95 on stale-tab render)
  version = false,
  specs = {
    {
      "AstroNvim/astrocore",
      opts = {
        mappings = {
          n = {
            ["<Leader>c"] = { function() close_buffer() end, desc = "Close buffer" },
            ["<Leader>C"] = { function() close_buffer(true) end, desc = "Force close buffer" },
          },
        },
        autocmds = {
          -- neo-tree's git watcher misses repos nested under a non-git tree root
          neotree_repo_git_flags = {
            {
              event = { "FocusGained", "BufWritePost", "TermClose", "ShellCmdPost" },
              desc = "Refresh git flags on repo root directories in Neo-tree",
              callback = function() refresh_all_git_summaries() end,
            },
          },
          cd_to_dir_arg = {
            {
              event = "VimEnter",
              desc = "cd into directory passed as argument (nvim <dir>)",
              callback = function()
                local arg = vim.fn.argv(0)
                if arg ~= "" and vim.fn.isdirectory(arg) == 1 then
                  vim.cmd.cd(vim.fn.fnameescape(arg))
                end
              end,
            },
          },
        },
      },
    },
  },
  opts = function(_, opts)
    local fs = opts.filesystem or {}
    opts.filesystem = fs
    fs.bind_to_cwd = true
    -- `nvim <dir>`: open the tree as a sidebar, so opening a file keeps it;
    -- AstroNvim's "open_current" shows it in the window the file then takes
    fs.hijack_netrw_behavior = "open_default"
    fs.follow_current_file = { enabled = true }
    -- always show dotfiles and gitignored files; `H` still toggles per session
    fs.filtered_items = vim.tbl_deep_extend("force", fs.filtered_items or {}, {
      hide_dotfiles = false,
      hide_gitignored = false,
    })

    fs.components = fs.components or {}
    fs.components.name = name_with_git_flags

    -- git state changed (neo-tree file watcher): refresh every known repo root
    opts.event_handlers = opts.event_handlers or {}
    table.insert(opts.event_handlers, {
      event = "git_event",
      handler = refresh_all_git_summaries,
    })
    -- nothing to complete in the tree; without this, blink.cmp opens its menu
    -- when the `/` filter closes while still in insert mode
    table.insert(opts.event_handlers, {
      event = "neo_tree_buffer_enter",
      handler = function() vim.b.completion = false end,
    })
    -- `nvim <dir>` puts an empty buffer beside the tree: drop it after the
    -- first file opens
    table.insert(opts.event_handlers, {
      event = "neo_tree_window_after_open",
      handler = function()
        if not opened_on_dir then return end
        opened_on_dir = false
        for _, win in ipairs(editor_wins()) do
          local buf = vim.api.nvim_win_get_buf(win)
          if is_blank(buf) then return on_next_file(buf) end
        end
      end,
    })

    -- `M`: preview the file under the cursor with :Glow (init.lua)
    opts.commands = opts.commands or {}
    opts.commands.glow = function(state)
      local node = state.tree:get_node()
      if node.type == "file" then vim.cmd.Glow(node.path) end
    end
    opts.window = opts.window or {}
    opts.window.mappings = opts.window.mappings or {}
    opts.window.mappings["M"] = "glow"
    -- free Space for <Leader>: neo-tree's default is spelled "<space>", so
    -- AstroNvim's `["<Space>"] = false` misses it and toggle_node shadows leader
    opts.window.mappings["<Space>"] = nil
    opts.window.mappings["<space>"] = "none"

    -- `/`: filter the visible rows only;
    -- `g/`: neo-tree's default `/`, which also searches closed folders.
    -- Set on `filesystem`, whose default `/` wins over `opts.window`
    fs.window = fs.window or {}
    fs.window.mappings = fs.window.mappings or {}
    fs.window.mappings["/"] = { filter_visible, desc = "filter_visible" }
    fs.window.mappings["g/"] = "fuzzy_finder"

    -- stage / unstage the file or directory under the cursor; by default
    -- these keys exist only in the Git tab. `gt` toggles files, but on a
    -- directory it only stages
    fs.window.mappings["ga"] = "git_add_file"
    fs.window.mappings["gu"] = "git_unstage_file"
    fs.window.mappings["gt"] = "git_toggle_file_stage"
  end,
}
```

Or in one shot from a shell:

```bash
mkdir -p ~/.config/nvim/lua/plugins
cat > ~/.config/nvim/lua/plugins/neo-tree.lua <<'EOF'
-- paste the Lua block above here
EOF
```

### 2. Restart Neovim

Fully quit and reopen. `:Lazy reload neo-tree.nvim` is not enough for the
`VimEnter` autocmd, since that event only fires at startup.

### 3. Verify

Headless check that cwd follows the directory argument:

```bash
cd /tmp && nvim --headless ~/some/project/ \
  +'lua vim.defer_fn(function() print(vim.fn.getcwd()); vim.cmd("qa!") end, 1500)'
```

Expected output: the project path, not `/tmp`.

Manual check:

1. `nvim ~/some/project/`
2. `:pwd` shows `~/some/project`.
3. Open a file in a subfolder, then press `<Space>e`. The tree opens at the
   project root (cwd), expanded down to that file with the cursor on it.
4. In a folder containing several repos/worktrees, a dirty one shows as
   `feat-x *+%` with a colored name; clean ones look unchanged.
5. Close the last file with `<Space>c`. The tree takes the focus and nearly
   the full width. Open a file: the tree returns to its previous width.
   Neovim also stays open after loading a session that lists old terminals.

## Repo root git flags

Neo-tree colors files/folders *inside* a repo, but not the repo root folder
itself or folders above it. The config wraps Neo-tree's `name` component:
any folder with a `.git` dir/file (repo or worktree) gets flags appended,
matching the shell prompt (`GIT_PS1_SHOWDIRTYSTATE`, `SHOWUNTRACKEDFILES`,
`SHOWSTASHSTATE`):

| Flag | Meaning |
|---|---|
| `*` | unstaged changes (or merge conflict) |
| `+` | staged changes |
| `$` | stash exists |
| `%` | untracked files |

Name and flags take one color, first match wins:

| Condition | Color (highlight group) |
|---|---|
| has `*` | orange (`NeoTreeGitModified`) |
| has `+` | teal (`NeoTreeGitStaged`) |
| has `%` | gold (`NeoTreeGitUntracked`) |
| only `$` | name normal, flags dim (`NeoTreeDimText`) |

Per-file markers inside a repo (AstroNvim defaults):

| Marker | Meaning |
|---|---|
| orange square | modified |
| `✓` (teal) | staged |
| `✗` (gold) | unstaged |
| `★` (gold) | untracked |
| `➜` | renamed |
| `◌` | ignored |

Refresh: async `git status --porcelain=v2 --show-stash` per repo root,
cached 1s, re-run on Neo-tree's `git_event`, `FocusGained`,
`BufWritePost`, `TermClose` (e.g. lazygit) and `ShellCmdPost`.

## Git tools

### gitsigns.nvim (built into AstroNvim, no config needed)

Gutter signs for added/changed/deleted lines. Keymaps are buffer-local,
active in files inside a git repo:

| Key | Action |
|---|---|
| `]g` / `[g` | next / previous hunk |
| `]G` / `[G` | last / first hunk |
| `<Leader>gp` | preview hunk inline |
| `<Leader>gs` / `<Leader>gS` | stage (toggle) hunk / stage buffer |
| `<Leader>gr` / `<Leader>gR` | reset hunk / reset buffer |
| `<Leader>gl` / `<Leader>gL` | blame line / full blame |
| `<Leader>gd` | diff current buffer vs index |
| `ig` | text object: inside hunk (e.g. `vig`, `dig`) |

Visual mode `<Leader>gs` / `<Leader>gr` stage / reset only selected lines.

### diffview.nvim

Create `~/.config/nvim/lua/plugins/diffview.lua`:

```lua
-- first existing ref wins; origin/HEAD is often unset (fix: git remote set-head origin -a)
local base_candidates = { "origin/HEAD", "origin/main", "origin/master", "main", "master" }

local function review_base()
  for _, ref in ipairs(base_candidates) do
    vim.fn.system { "git", "rev-parse", "--verify", "--quiet", ref }
    if vim.v.shell_error == 0 then return ref end
  end
end

local function close_or(cmd)
  return function()
    if require("diffview.lib").get_current_view() then
      vim.cmd "DiffviewClose"
    else
      vim.cmd(cmd)
    end
  end
end

return {
  "sindrets/diffview.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  cmd = {
    "DiffviewOpen",
    "DiffviewClose",
    "DiffviewToggleFiles",
    "DiffviewFocusFiles",
    "DiffviewRefresh",
    "DiffviewFileHistory",
  },
  specs = {
    {
      "AstroNvim/astrocore",
      opts = {
        mappings = {
          n = {
            ["<Leader>gD"] = { close_or "DiffviewOpen", desc = "Diffview toggle (changes)" },
            ["<Leader>gh"] = { close_or "DiffviewFileHistory %", desc = "Diffview file history" },
            ["<Leader>gH"] = { close_or "DiffviewFileHistory", desc = "Diffview repo history" },
            ["<Leader>gm"] = {
              function()
                local base = review_base()
                if not base then
                  vim.notify("No base branch found (" .. table.concat(base_candidates, ", ") .. ")", vim.log.levels.WARN)
                  return
                end
                close_or("DiffviewOpen " .. base .. "...HEAD")()
              end,
              desc = "Diffview vs merge-base (review)",
            },
          },
        },
      },
    },
  },
  opts = {
    enhanced_diff_hl = true,
    view = {
      merge_tool = { layout = "diff3_mixed" },
    },
    keymaps = {
      view = { { "n", "q", "<Cmd>DiffviewClose<CR>", { desc = "Close Diffview" } } },
      file_panel = { { "n", "q", "<Cmd>DiffviewClose<CR>", { desc = "Close Diffview" } } },
      file_history_panel = { { "n", "q", "<Cmd>DiffviewClose<CR>", { desc = "Close Diffview" } } },
    },
  },
}
```

Restart Neovim; lazy.nvim installs it (or run `:Lazy install`).

| Key | Action |
|---|---|
| `<Leader>gD` | toggle whole-repo diff (working tree + staged vs HEAD) |
| `<Leader>gh` | history of current file |
| `<Leader>gH` | history of the repo |
| `<Leader>gm` | diff vs merge-base with `origin/HEAD`/`origin/main`/`main` (PR review) |
| `q` | close Diffview (any Diffview panel/buffer) |

Inside Diffview (defaults): `<Tab>` / `<S-Tab>` next / previous file,
`-` stage/unstage entry in the file panel, `S` stage all, `X` restore
entry, `gf` open file in previous tab, `g?` help, `g<C-x>` cycle layout.
Merge conflicts open a 3-way view (`diff3_mixed`): `<leader>co` /
`<leader>ct` / `<leader>cb` / `<leader>ca` choose ours / theirs / base /
all for the conflict under cursor, `]x` / `[x` jump between conflicts.

Git tools gotchas:

- Diffview opens in a **new tab**. `q` or the same `<Leader>g` key closes
  it; `:tabclose` leaves Diffview state behind, prefer `q`.
- Inside Diffview, its buffer-local `<leader>e` (focus file panel) and
  `<leader>b` (toggle panel) shadow Neo-tree `<Leader>e` / buffer keys.
- `<Leader>gd` (gitsigns) diffs one buffer; `<Leader>gD` (diffview) shows
  every changed file.
- `<Leader>gm` and `<Leader>gD` use Neovim's **cwd** repo, not the current
  file's repo. With a non-git cwd (e.g. `~/personal/vue-ui`), `:cd` into
  the worktree first (or `:DiffviewOpen -C<path>`).
- `origin/HEAD` is often unset in clones; `git remote set-head origin -a`
  sets it. The keymap falls back to `origin/main`, `origin/master`,
  `main`, `master`.
- Plugin version pinned in `lazy-lock.json`; copy that file too for an
  identical setup, `:Lazy update` to bump.

## Coding time (codetime.dev)

Sends Neovim activity to https://codetime.dev (same dashboard as the
VS Code / Zed extensions) with
[acfatah/codetime-dev.nvim](https://github.com/acfatah/codetime-dev.nvim),
and shows **today's dashboard minutes** (all editors and machines) in the
statusline.

Create `~/.config/nvim/lua/plugins/codetime-dev.lua`:

```lua
-- token: $CODETIME_TOKEN or ~/.codetime/config.json (codetime-cli), never put it here
return {
  {
    "acfatah/codetime-dev.nvim",
    event = "VeryLazy",
    opts = {},
  },
  {
    "rebelot/heirline.nvim",
    opts = function(_, opts)
      -- AstroNvim v6 statusline tail: fill, lsp, virtual_env, treesitter, nav, mode
      table.insert(opts.statusline, #opts.statusline - 4, {
        condition = function() return package.loaded.codetime_dev ~= nil end,
        provider = function()
          local text = require("codetime_dev").format_today()
          return text and ("󱑎 " .. text .. " ") or ""
        end,
      })

      -- refresh while idle; the value otherwise only redraws on other events
      local timer = vim.uv.new_timer()
      timer:start(60000, 60000, vim.schedule_wrap(function() vim.cmd.redrawstatus() end))
    end,
  },
}
```

Token (never put it in the config or dotfiles), first match wins:

1. `$CODETIME_TOKEN`
2. `~/.codetime/config.json`, written by codetime-cli:

   ```bash
   npm i -g codetime-cli
   codetime token set <token>   # from codetime.dev/dashboard/settings
   ```

Requires `curl`. Restart Neovim; lazy.nvim installs it. The statusline
shows `󱑎 1h 23m` (before the LSP section).

| Command | Action |
|---|---|
| `:CodeTimeDevStatus` | token source (masked), sent/queued, last error, today |
| `:CodeTimeDevDashboard` | open the dashboard in the browser |
| `:CodeTimeDevReload` | re-read token, resume after a 401 |

Sent per event (parity with VS Code): project (git root/cwd name),
filetype, relative + absolute path, editor `Neovim`, OS + arch, event
type/time, read/write, git `origin` URL and branch. No file contents.

codetime.dev gotchas:

- Absolute paths include your username and git remote URLs; both leave
  the machine.
- Offline: events queue in memory (max 500) and retry every minute;
  they are lost if Neovim exits first.
- A rejected token pauses sending with one warning; fix it, then
  `:CodeTimeDevReload`.
- `~/.codetime/config.json` is a secret: do not commit it to dotfiles.
- The statusline item is empty until the first dashboard fetch (a few
  seconds after startup) and while offline with no data yet.
- The statusline insert position assumes AstroNvim v6's layout
  (`#opts.statusline - 4`); recheck after a major AstroNvim upgrade.

## Tag editing (HTML, Vue)

VS Code-style pair-tag editing: rename an opening tag and the closing tag
follows; type `>` and the closing tag appears. AstroNvim already bundles
[windwp/nvim-ts-autotag](https://github.com/windwp/nvim-ts-autotag) for
this (loaded on `User AstroFile`), and it aliases `vue` to its `html`
rules, so Vue `<template>` blocks work too. It only acts when the
buffer's Treesitter parser exists; without the `html` parser it silently
does nothing until `auto_install` fetches it. So pin the parsers.

Create `~/.config/nvim/lua/plugins/tag-editing.lua`:

```lua
-- Pair-tag editing (HTML, Vue, JSX/TSX): nvim-ts-autotag ships with
-- AstroNvim and renames/closes tags; it needs the Treesitter parser of
-- the buffer's language, so pin the ones it uses here.
---@type LazySpec
return {
  "AstroNvim/astrocore",
  ---@type AstroCoreOpts
  opts = {
    treesitter = {
      ensure_installed = { "html", "vue", "css", "javascript", "typescript", "tsx" },
    },
  },
}
```

AstroCore declares `opts_extend = { "treesitter.ensure_installed" }`, so
this list is appended to AstroNvim's defaults, not a replacement. Restart
Neovim; missing parsers install on startup.

Usage:

- **Rename:** change the opening or closing tag name in insert mode (for
  example `ciw` on `div`, type `section`, `<Esc>`); the other tag follows.
- **Auto-close:** type `<div>` and get `<div></div>`, cursor inside.
- **Debug:** `:checkhealth nvim-treesitter` lists installed parsers;
  `:checkhealth nvim-ts-autotag` and `:InspectTree` show whether the
  buffer parses.

Tag editing gotchas:

- Normal-mode edits that never enter insert mode (`r`, `x`) do not sync
  the pair.
- A parse error near the tag (unclosed attribute quote, stray `<`) breaks
  pairing until it is fixed.

## Sessions: restore terminals

AstroNvim bundles
[stevearc/resession.nvim](https://github.com/stevearc/resession.nvim)
(`<Leader>S` keys; autosaves `Last Session` and a per-cwd dirsession on
exit), but a restored session drops toggleterm terminals. A small
resession extension saves them and reopens the ones that were open.

AstroNvim also leaves named sessions as they were last saved by hand. The
config below saves the current one every 60 seconds and on quit. It also
opens Neo-tree after any session loads, because sessions never include the
tree's window.

Create `~/.config/nvim/lua/plugins/resession.lua`:

```lua
---@type LazySpec
return {
  "stevearc/resession.nvim",
  opts = {
    extensions = { terminals = {} },
    autosave = { enabled = true, interval = 60, notify = false },
  },
  specs = {
    {
      "AstroNvim/astrocore",
      opts = function(_, opts)
        -- Must run before AstroNvim's own quit save, which switches the current
        -- session to "Last Session" and then the directory's one.
        table.insert(opts.autocmds.resession_auto_save, 1, {
          event = "VimLeavePre",
          desc = "Save the current session on close",
          callback = function() require("resession").save_all { notify = false } end,
        })
        -- Sessions never include the tree's window. Scheduled, because resession
        -- still reloads the current buffer after this event.
        opts.autocmds.neotree_after_session_load = {
          {
            event = "User",
            pattern = "ResessionLoadPost",
            desc = "Open Neo-tree after loading a session",
            callback = vim.schedule_wrap(function() vim.cmd.Neotree "show" end),
          },
        }
      end,
    },
  },
}
```

Create `~/.config/nvim/lua/resession/extensions/terminals.lua` (resession
loads extension `terminals` from `resession.extensions.terminals` on the
runtimepath). It needs `lua/tmux_term.lua` from
[Terminals that outlive Neovim](#terminals-that-outlive-neovim-tmux):

```lua
-- Save toggleterm terminals (id, cmd, cwd, layout); reopen them on load.
-- Terminals that run in tmux (see tmux_term.lua) reattach to their programs.
local M = {}

M.on_save = function()
  local ok, tt = pcall(require, "toggleterm.terminal")
  if not ok then return {} end
  local out = {}
  for _, t in ipairs(tt.get_all(true)) do -- true = include hidden
    table.insert(out, {
      id = t.id,
      cmd = t.cmd,
      dir = t.dir, -- cwd the term was spawned in
      direction = t.direction,
      open = t:is_open(),
      tmux_base = t.tmux_base, -- set only when the term runs in tmux
    })
  end
  return out
end

-- Detach the previous session's tmux terminals; their programs keep running
M.on_pre_load = function()
  require("tmux_term").base = nil
  local ok, tt = pcall(require, "toggleterm.terminal")
  if not ok then return end
  for _, t in ipairs(tt.get_all(true)) do
    if t.tmux_base then t:shutdown() end
  end
end

local function restore(t)
  if t.cmd then
    if t.open then
      require("astrocore").toggle_term_cmd { cmd = t.cmd, dir = t.dir, direction = t.direction }
    end
    return
  end
  -- Reattach hidden tmux terminals too, so new terminals do not take their ids
  local tmux_base = require("tmux_term").enabled() and t.tmux_base or nil
  if not t.open and not tmux_base then return end
  require("lazy").load { plugins = { "toggleterm.nvim" } }
  local term = require("toggleterm.terminal").Terminal:new {
    id = t.id,
    dir = t.dir,
    direction = t.direction,
    tmux_base = tmux_base,
  }
  -- `new` returns the terminal that has this id, if one is still running
  if t.open then
    if not term:is_open() then term:open() end
  elseif not term.bufnr then
    term:spawn()
  end
end

M.on_post_load = function(data)
  vim.schedule(function() -- wait until windows/buffers are restored
    for _, t in ipairs(data or {}) do
      restore(t)
    end
  end)
end

return M
```

Usage: save with `<Leader>Ss` (or just quit; autosave runs on exit),
restore with `<Leader>Sl` (last session) or `<Leader>S.` (this cwd). Each
terminal that was open comes back with its command, directory and layout
(float, horizontal, vertical).

Session gotchas:

- **Named sessions** are autosaved only after you load or save one in that
  Neovim, and each save overwrites the stored layout. To keep a fixed
  snapshot, turn `autosave` off and remove the `specs` block.
- **Plain shells** reattach to their tmux session with their programs
  still running, whether they were open or hidden. Inside tmux, or without
  tmux installed, only the open ones come back, as new shells.
- **Terminals with a command,** such as lazygit, run it again. They are
  reopened only if they were open at save time.

### Open sessions from the shell

`nvim` has no short way to start in a saved session, so
`shell/nvim-sessions.bash` adds Bash functions for it:

| Command | Effect |
|---|---|
| `nvim:session:open [name]` | Opens a named session, or shows a picker without a name |
| `nvim:session:last` | Opens the session autosaved on the last quit |
| `nvim:session:here` | Opens the session saved for the current folder |
| `nvim:session:list` | Prints the named sessions without opening Neovim |

Tab completes session names after `nvim:session:open`.

Create `~/.config/nvim/shell/nvim-sessions.bash` (a clone of this repo
already has it):

```bash
# Neovim session commands for Bash (AstroNvim + resession.nvim).
# Source this file from ~/.bashrc or ~/.bash_aliases.
#
#   nvim:session:open [name]  open a named session, or pick one
#   nvim:session:last         open the session autosaved on the last quit
#   nvim:session:here         open the session saved for this folder
#   nvim:session:list         print the named sessions

# Print the names of the saved sessions, one per line.
_nvim_session_names() {
    local file
    for file in "${XDG_DATA_HOME:-$HOME/.local/share}"/nvim/session/*.json; do
        [ -e "$file" ] || continue
        file=${file##*/}
        printf '%s\n' "${file%.json}"
    done
}

# _nvim_session_load <folder> <name>: check that the session exists, then
# load it. The name goes through the environment, so quotes in it are safe.
_nvim_session_load() {
    # resession.nvim stores "/" and ":" as "_" in file names
    local file="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/$1/${2//[\/:]/_}.json"
    if [ ! -f "$file" ]; then
        printf 'No saved session: %s\n' "$2" >&2
        return 1
    fi
    NVIM_SESSION_DIR="$1" NVIM_SESSION_NAME="$2" nvim -c \
        'lua require("resession").load(vim.env.NVIM_SESSION_NAME, { dir = vim.env.NVIM_SESSION_DIR })'
}

nvim:session:open() {
    if [ -n "$1" ]; then
        _nvim_session_load session "$1"
    else
        nvim -c 'lua require("resession").load()'
    fi
}

nvim:session:last() { _nvim_session_load session "Last Session"; }
nvim:session:here() { _nvim_session_load dirsession "$(pwd -P)"; }
nvim:session:list() { _nvim_session_names; }

# Tab-complete session names for nvim:session:open.
_nvim_session_complete() {
    local name
    COMPREPLY=()
    while IFS= read -r name; do
        if [[ $name == "$2"* ]]; then
            COMPREPLY+=("$(printf '%q' "$name")")
        fi
    done < <(_nvim_session_names)
}
complete -F _nvim_session_complete nvim:session:open
```

Load it from `~/.bashrc` or `~/.bash_aliases`, then open a new terminal:

```bash
if [ -f ~/.config/nvim/shell/nvim-sessions.bash ]; then
    . ~/.config/nvim/shell/nvim-sessions.bash
fi
```

Optional: Bash breaks words at `:`, so Tab does not complete the command
names themselves. This line, in the same file, turns that on:

```bash
COMP_WORDBREAKS=${COMP_WORDBREAKS//:/}
```

It affects every command: a path after a colon, as in
`PATH=/usr/bin:/usr/loc`, no longer completes.

A named or per-folder session whose project folder was moved or deleted
fails to load with `E344: Can't find directory`. Restore the folder, or
delete the session with `<Leader>Sd` (`<Leader>SD` for a dirsession).

## Terminals: float by default, F8 for lazygit

AstroNvim's toggleterm opens plain terminals (`<F7>`, `<C-'>`,
`<Leader>tn`, `<Leader>tp`) as a horizontal split. Make float the default
direction, and toggle lazygit with `<F8>`.

Create `~/.config/nvim/lua/plugins/toggleterm.lua`:

```lua
-- Open terminals floating by default (toggleterm's default is horizontal).
-- Explicit directions (<Leader>th / <Leader>tv, neo-tree Th / Tv) still win.
-- <F8> toggles lazygit in the same terminal as <Leader>gg, and hides it without
-- quitting. <F7> inside lazygit switches to the normal terminal, and <F8>
-- inside a normal terminal switches back.
-- Shift+F7 lists the plain terminals to pick one, from anywhere.
-- <F12> inside a floating terminal, lazygit included, toggles fullscreen.
-- Plain terminals run in tmux, so their programs survive quitting Neovim; see
-- lua/tmux_term.lua.

local toggle_lazygit -- AstroNvim's <Leader>gg action, set in `specs` below

-- Run `open` to show another terminal, ready to type. Both steps are scheduled:
-- closing a terminal queues a stopinsert, and opening one restores its last mode.
local function open_ready(open)
  vim.schedule(function()
    open()
    vim.schedule(function() vim.cmd "startinsert" end)
  end)
end

-- :ToggleTerm would close a terminal that is already visible, such as a split,
-- so focus that one instead.
local function lazygit_to_terminal(lazygit)
  lazygit:close()
  open_ready(function()
    local visible = vim.iter(require("toggleterm.terminal").get_all()):find(function(t) return t:is_open() end)
    if visible then
      visible:focus()
    else
      vim.cmd "ToggleTerm"
    end
  end)
end

-- A split stays visible behind lazygit. A float closes, and is saved as the
-- last view so <F7> returns to this terminal and not to the first one.
local function terminal_to_lazygit(term)
  if term:is_float() then
    term:close()
    require("toggleterm.ui").save_terminal_view({ term.id }, term.id)
  end
  open_ready(toggle_lazygit)
end

-- Terminals can send Shift+F7 as <F19>, so map both names.
local select_keys = { "<F19>", "<S-F7>" }

local function terminal_label(term)
  local name = term.display_name
    or term.tmux_base and ("nvim@%s-%d"):format(term.tmux_base, term.id)
    or term:_display_name()
  return ("%d: %s"):format(term.id, name)
end

-- Like :TermSelect, but usable inside a terminal. toggleterm closes a float as
-- soon as the list takes focus, so cancelling has to reopen it.
local function select_terminal()
  require("lazy").load { plugins = { "toggleterm.nvim" } }
  local terms = require "toggleterm.terminal"
  local terminals = terms.get_all()
  if #terminals == 0 then return vim.notify "No terminals are open yet" end
  local focused = terms.get_focused_id()
  local current = focused and terms.get(focused, true)
  local typing = vim.api.nvim_get_mode().mode == "t"
  -- Without these, <F7> would open a terminal on top of the list.
  local keys = {}
  for _, key in ipairs { "<F7>", unpack(select_keys) } do
    keys[key] = { "cancel", mode = { "n", "i" } }
  end
  vim.ui.select(terminals, {
    prompt = "Terminals",
    format_item = terminal_label,
    snacks = { win = { input = { keys = keys }, list = { keys = keys } } },
  }, function(term)
    local target = term or current
    if not target then return end
    local function show()
      if target:is_open() then
        target:focus()
      else
        target:open()
      end
    end
    if term or typing then
      open_ready(show)
    else
      vim.schedule(show)
    end
  end)
end

-- Switch a float between its normal size and the whole editor. The sizes are
-- functions so the float still fits after Neovim is resized.
local function toggle_fullscreen(term)
  if not term:is_float() then return end
  local o = term.float_opts
  if term.normal_float then
    o.width, o.height, o.row, o.col = unpack(term.normal_float, 1, 4)
    term.normal_float = nil
  else
    term.normal_float = { o.width, o.height, o.row, o.col }
    o.width = function() return vim.o.columns - 2 end -- 2 for the border
    o.height = function() return vim.o.lines - vim.o.cmdheight - 2 end
    o.row, o.col = 0, 0
  end
  require("toggleterm.ui").update_float(term)
end

---@type LazySpec
return {
  "akinsho/toggleterm.nvim",
  specs = {
    {
      "AstroNvim/astrocore",
      opts = function(_, opts)
        for _, key in ipairs(select_keys) do
          opts.mappings.n[key] = { select_terminal, desc = "Select terminal" }
        end
        opts.mappings.n["<Leader>uT"] =
          { function() require("tmux_term").toggle() end, desc = "Toggle tmux for new terminals" }
        -- AstroNvim only sets <Leader>gg when git and lazygit are installed
        local lazygit = opts.mappings.n["<Leader>gg"]
        if not lazygit then return end
        toggle_lazygit = lazygit[1]
        opts.mappings.n["<F8>"] = { toggle_lazygit, desc = "Toggle lazygit" }
      end,
    },
  },
  opts = function(_, opts)
    opts.direction = "float"
    opts.shell = function() return require("tmux_term").shell() end
    local on_create = opts.on_create
    opts.on_create = function(t)
      if on_create then on_create(t) end -- keep AstroNvim's own mappings
      local function map(lhs, rhs, desc) vim.keymap.set({ "n", "t" }, lhs, rhs, { desc = desc, buffer = t.bufnr }) end
      map("<F12>", function() toggle_fullscreen(t) end, "Toggle fullscreen")
      for _, key in ipairs(select_keys) do
        map(key, select_terminal, "Select terminal")
      end
      if t.cmd and t.cmd:match "^lazygit" then
        map("<F8>", function() t:toggle() end, "Toggle lazygit")
        map("<F7>", function() lazygit_to_terminal(t) end, "Switch to terminal")
      elseif toggle_lazygit and not t.hidden then -- hidden: AstroNvim's node, gdu, btm, ...
        map("<F8>", function() terminal_to_lazygit(t) end, "Switch to lazygit")
      end
    end
  end,
}
```

Terminals that pass their own direction keep it: `<Leader>th` and
`<Leader>tv` still split, and a restored session reopens each terminal in
the layout it was saved with.

`<F8>` opens the same lazygit terminal as `<Leader>gg`. Pressed inside
lazygit, it hides the window and leaves lazygit running, so the next
`<F8>` returns to the same place. Quit lazygit with `q` to end it. The key
is set only when `git` and `lazygit` are installed.

`<F7>` inside lazygit hides it and switches to the normal terminal, or
focuses that terminal if it is already visible in a split. `<F8>` inside a
normal terminal switches back to lazygit. Programs in that terminal no
longer receive `<F8>`, such as `htop` or `mc`.

`Shift+F7` lists the plain terminals with their numbers, from a file or from
inside any terminal, and opens the one you pick. `<F7>`, `Shift+F7` or
`<Esc>` closes the list and returns to the terminal you were in. Lazygit is
not in the list; use `<F8>`. Many terminals send `Shift+F7` as `<F19>`, so
both names are mapped.

`<F12>` inside a floating terminal, lazygit included, switches it between
its normal size and the whole Neovim window. Each terminal keeps its size
while hidden, until its program exits or you quit Neovim. In a split it
does nothing. Programs in the terminal no longer receive `<F12>`.

## Terminals that outlive Neovim (tmux)

Plain terminals run in tmux, so quitting Neovim leaves their programs
running, and loading the session reattaches them. This needs `tmux`
(tested with 3.4); without it, terminals are plain shells.

Create `~/.config/nvim/lua/tmux_term.lua`:

```lua
-- Run plain toggleterm terminals in tmux, so their programs outlive Neovim.
-- Each terminal gets its own tmux session, "nvim@<base>-<terminal id>". <base>
-- is the loaded named session, or else the working directory's path from home.
-- Inside tmux this is off: the outer tmux already keeps Neovim running, and
-- nesting would mean pressing the prefix twice.
-- <Leader>uT turns it off and on for new terminals. To start with it off, set
-- `vim.g.tmux_terminals = false` in init.lua.
local M = {
  base = nil, -- shared by all terminals until another session is loaded
}

function M.enabled()
  return vim.g.tmux_terminals ~= false and not vim.env.TMUX and vim.fn.executable "tmux" == 1
end

-- Terminals that are already open stay as they are
function M.toggle()
  vim.g.tmux_terminals = vim.g.tmux_terminals == false
  local state = vim.g.tmux_terminals and "on" or "off"
  if vim.g.tmux_terminals and not M.enabled() then
    state = "on, but not used " .. (vim.env.TMUX and "inside tmux" or "without tmux installed")
  end
  require("astrocore").notify("tmux for new terminals: " .. state)
end

local function compute_base()
  local session = require("resession").get_current_session_info()
  local name
  if session and session.dir == "session" and session.name ~= "Last Session" then
    name = session.name
  else
    name = vim.fn.fnamemodify(vim.fn.getcwd(-1, -1), ":~"):gsub("^~?/", "")
    if name == "~" then name = "home" end
  end
  -- tmux reserves "." and ":", and tmux-resurrect skips the screen contents of
  -- sessions with "/" in their name
  return (name:gsub("[^%w_-]", "_"))
end

-- toggleterm's `shell` option. toggleterm does not say which terminal it is
-- for, but it calls this inside the new terminal's buffer. It also calls it
-- without one, to detect the shell type, which gets the plain shell.
function M.shell()
  if not M.enabled() then return vim.o.shell end
  local buf = vim.api.nvim_get_current_buf()
  local term = vim.iter(require("toggleterm.terminal").get_all(true)):find(function(t) return t.bufnr == buf end)
  if not term or term.job_id then return vim.o.shell end
  M.base = term.tmux_base or M.base or compute_base()
  term.tmux_base = M.base
  -- -A attaches when the session exists.
  return ("tmux new-session -A -s %s ';' set-option status off"):format(
    vim.fn.shellescape(("nvim@%s-%d"):format(M.base, term.id))
  )
end

return M
```

`toggleterm.lua` above uses it through `opts.shell`. Terminals with their
own command (lazygit, node, btm) do not run in tmux.

Each terminal is one tmux session:

| Neovim session | tmux session of terminal 1 |
|---|---|
| Named `vue-ui` | `nvim@vue-ui-1` |
| None, or a dirsession, in `~/personal/vue-ui` | `nvim@personal_vue-ui-1` |

Attach from any shell with `tmux attach -t '=nvim@vue-ui-1'`. The status
bar is hidden in these sessions; the tmux prefix and `b` shows it, if
`tmux.conf` binds that key to `set status`.

`<Leader>uT` turns tmux off and on for new terminals, until Neovim quits.
It is on by default; to start with it off, add this to `init.lua`:

```lua
vim.g.tmux_terminals = false
```

Tmux terminal gotchas:

- **Inside tmux it is off.** When Neovim itself runs inside tmux (`$TMUX`
  is set), terminals are plain shells, because nesting would need the
  prefix twice. Their programs stop when Neovim quits.
- **Scroll with the mouse wheel or tmux copy mode.** Neovim's terminal
  buffer holds only the visible screen.
- **Detaching closes the terminal window.** The program keeps running, and
  `<F7>` reattaches it.
- **Leftover sessions are reused.** Without a loaded session, a new
  terminal attaches to an existing tmux session of the same name, in its
  old folder. End one with `exit`, or with `tmux kill-session`.
- **Load and save sessions with tmux on.** With it off, open tmux terminals
  come back as plain shells and hidden ones do not come back. Saving then
  drops their tmux names. The programs keep running in tmux.
- **Two Neovims on one session** show the same terminals.

## Marks: swap ' and `

Vim has two mark jumps: `` `a `` goes to the exact line and column of
mark `a`, and `'a` goes to the first non-blank of its line. The exact jump
is the more useful one, so put it on the easier key.

Create `~/.config/nvim/lua/plugins/marks.lua`:

```lua
-- Swap ' and ` for marks: ' jumps to the exact line and column (Vim's `),
-- and ` jumps to the first non-blank of the line (Vim's ').
-- The exact jump is the more useful one, and ' is easier to reach.
local swap = {
  ["'"] = { "`", desc = "Jump to mark (exact position)" },
  ["`"] = { "'", desc = "Jump to mark (line)" },
}

---@type LazySpec
return {
  "AstroNvim/astrocore",
  ---@type AstroCoreOpts
  opts = {
    mappings = {
      n = swap,
      x = swap,
      o = swap,
    },
  },
}
```

The swap covers normal, visual and operator-pending mode, so `d'a` deletes
up to the exact mark position and ``d`a`` deletes whole lines.

## What each piece does

| Piece | Effect |
|---|---|
| `VimEnter` autocmd `cd_to_dir_arg` | `nvim <dir>` sets cwd to `<dir>`; also fixes pickers/grep root |
| `bind_to_cwd = true` | Tree root and `:cd` stay in sync both ways |
| `follow_current_file` | Tree highlights the file you switch to |
| `filtered_items` | Dotfiles and gitignored files always shown (`H` toggles) |
| `/` and `g/` in the tree | `/` filters the visible rows as you type and highlights matches, and Enter opens the selected file or expands the selected folder; `g/` also searches closed folders; in both, a capital letter makes the search case-sensitive |
| `ga`, `gu` and `gt` in the tree | `ga` stages and `gu` unstages the file or directory under the cursor; `gt` toggles a file, but on a directory it only stages |
| `neo_tree_buffer_enter` handler | Turns completion off in the tree, so no menu opens over it |
| `components.name = name_with_git_flags` | Appends `*+$%` + color to repo/worktree root folders |
| `<Space>c` / `<Space>C` (`close_buffer`) | After the last file closes, focuses a widened tree instead of an empty buffer; opening a file restores the width and drops that buffer |
| autocmd `neotree_repo_git_flags` + `git_event` handler | Refresh flags after focus/save/terminal/git changes |
| `tag-editing.lua` parser pin | nvim-ts-autotag renames and closes tags in HTML, Vue, JSX/TSX |
| `resession.lua` + `extensions/terminals.lua` | Sessions save and reopen toggleterm terminals; the current session autosaves every 60 seconds and on quit; Neo-tree opens after a session loads |
| `tmux_term.lua` + `toggleterm.lua` `shell` | Outside tmux, plain terminals run in `nvim@...` tmux sessions and survive quitting Neovim |
| `toggleterm.lua` `<Leader>uT` | Turns tmux off and on for new terminals |
| `shell/nvim-sessions.bash` | `nvim:session:*` Bash commands open and list saved sessions |
| `toggleterm.lua` `direction = "float"` | Plain terminals open floating instead of a horizontal split |
| `toggleterm.lua` `<F8>` | Shows and hides lazygit without quitting it |
| `toggleterm.lua` `<F7>` in lazygit, `<F8>` in a terminal | Switch between lazygit and the normal terminal |
| `toggleterm.lua` `Shift+F7` (`<F19>`) | Lists the plain terminals and opens the picked one |
| `toggleterm.lua` `<F12>` in a floating terminal | Toggles fullscreen, lazygit included |
| `marks.lua` swap | `'` jumps to the exact mark position, `` ` `` to the line |

## Gotchas

- **Disabled template files.** AstroNvim template files such as
  `lua/plugins/astrocore.lua` and `lua/community.lua` start with
  `if true then return {} end`. Edits there do nothing until that line is
  removed. The new `neo-tree.lua` does not have this line, so it is active.
- **Two-way binding.** With `bind_to_cwd = true`, changing the tree root (`<BS>`
  or `.`) also runs `:cd`. Set it to `false` if you don't want that.
- **`<Space>e` is AstroNvim's default** (`<Cmd>Neotree toggle<CR>`): tree
  rooted at cwd, open file revealed via `follow_current_file`. For a tree
  rooted at the current file's folder, run `:Neotree dir=%:p:h` instead.
- **Alternative: AstroNvim rooter.** Set `rooter = { autochdir = true }` in
  astrocore opts (or toggle with `<Leader>uA`) to auto-`cd` to the git or
  `package.json` root on every buffer switch.
- **Sessions.** resession may restore an old tree root. Run `:Neotree close`
  and reopen it.
- **One-off commands** that work without any config: `:Neotree dir=%:p:h` and
  `:Neotree reveal_force_cwd`.
- **Flags use one color.** Neo-tree's container inserts a space between
  separately highlighted chunks, so per-flag colors would render `* + %`.
- **Narrow sidebar.** At the default 30 columns, long folder names push the
  flags off the right edge. Widen with `window = { width = 40 }` in opts.
- **1-column pane after the last close.** Neovim keeps an empty window beside
  the widened tree, because AstroNvim sets `close_if_last_window` and the
  tree would quit as the last window.
- **External commits.** A `git commit` in another terminal shows up when
  Neovim regains focus (`FocusGained`) or on the next save/re-render.
- **New repos.** Whether a folder is a repo is cached per session; a
  `git init` inside the tree needs a Neovim restart to get flags.
- **Big monorepos.** Each visible repo root runs one `git status` per
  refresh; slow repos delay the flags, not the editor (it's async).
