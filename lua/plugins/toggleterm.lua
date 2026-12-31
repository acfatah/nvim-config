-- Open terminals floating by default (toggleterm's default is horizontal).
-- Explicit directions (<Leader>th / <Leader>tv, neo-tree Th / Tv) still win.
-- <F8> toggles lazygit in the same terminal as <Leader>gg, and hides it without
-- quitting. <F7> inside lazygit switches to the normal terminal, and <F8>
-- inside a normal terminal switches back.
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

---@type LazySpec
return {
  "akinsho/toggleterm.nvim",
  specs = {
    {
      "AstroNvim/astrocore",
      opts = function(_, opts)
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
      if t.cmd and t.cmd:match "^lazygit" then
        map("<F8>", function() t:toggle() end, "Toggle lazygit")
        map("<F7>", function() lazygit_to_terminal(t) end, "Switch to terminal")
      elseif toggle_lazygit and not t.hidden then -- hidden: AstroNvim's node, gdu, btm, ...
        map("<F8>", function() terminal_to_lazygit(t) end, "Switch to lazygit")
      end
    end
  end,
}
