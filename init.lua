-- This file simply bootstraps the installation of Lazy.nvim and then calls other files for execution
-- This file doesn't necessarily need to be touched, BE CAUTIOUS editing this file and proceed at your own risk.
local lazypath = vim.env.LAZY or vim.fn.stdpath "data" .. "/lazy/lazy.nvim"

if not (vim.env.LAZY or (vim.uv or vim.loop).fs_stat(lazypath)) then
  -- stylua: ignore
  local result = vim.fn.system({ "git", "clone", "--filter=blob:none", "https://github.com/folke/lazy.nvim.git", "--branch=stable", lazypath })
  if vim.v.shell_error ~= 0 then
    -- stylua: ignore
    vim.api.nvim_echo({ { ("Error cloning lazy.nvim:\n%s\n"):format(result), "ErrorMsg" }, { "Press any key to exit...", "MoreMsg" } }, true, {})
    vim.fn.getchar()
    vim.cmd.quit()
  end
end

vim.opt.rtp:prepend(lazypath)

-- validate that lazy is available
if not pcall(require, "lazy") then
  -- stylua: ignore
  vim.api.nvim_echo({ { ("Unable to load lazy from: %s\n"):format(lazypath), "ErrorMsg" }, { "Press any key to exit...", "MoreMsg" } }, true, {})
  vim.fn.getchar()
  vim.cmd.quit()
end

require "lazy_setup"
require "polish"

-- Define a custom command :Glow [file] (defaults to the current file)
vim.api.nvim_create_user_command('Glow', function(args)
  local file = args.args ~= '' and args.args or vim.fn.expand('%:p')
  if file == '' then return end
  local style = vim.fn.stdpath('config') .. '/glow-style.json'
  require('snacks').terminal({ 'glow', '-p', '-s', style, vim.fn.fnamemodify(file, ':p') })
end, { nargs = '?', complete = 'file' })

-- Define a custom command :Mdv [file] (defaults to the current file)
vim.api.nvim_create_user_command('Mdv', function(args)
  local file = args.args ~= '' and args.args or vim.fn.expand('%:p')
  if file == '' then return end
  require('snacks').terminal({ 'mdv', vim.fn.fnamemodify(file, ':p') })
end, { nargs = '?', complete = 'file' })

-- Define a custom command :Lazygit
vim.api.nvim_create_user_command('Lazygit', function()
  vim.cmd('terminal lazygit')
end, {})

