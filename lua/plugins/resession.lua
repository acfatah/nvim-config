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
      end,
    },
  },
}
