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
