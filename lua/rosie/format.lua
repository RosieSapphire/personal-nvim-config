vim.api.nvim_create_user_command("FuckOffEOLWhitespace", function(opts)
        local view = vim.fn.winsaveview()
        vim.cmd(
                string.format(
                        [[keeppatterns %d,%ds/\s\+$//e]],
                        opts.line1,
                        opts.line2
                )
        )
        vim.fn.winrestview(view)
end, { range = "%", desc  = "Strip trailing whitespace" })
