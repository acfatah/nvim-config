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
