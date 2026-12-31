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
