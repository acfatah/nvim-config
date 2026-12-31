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
