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
