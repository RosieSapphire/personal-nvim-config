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

vim.api.nvim_create_user_command("SortChars", function(opts)
        if opts.args:find("[^iu%s]") then
                vim.notify(
                        "SortChars: unknown flag in '" ..
                        opts.args ..
                        "' (use i, u)",
                        vim.log.levels.ERROR
                )
                return
        end

        local icase  = opts.args:find("i") and "i" or ""
        local unique = opts.args:find("u") ~= nil
        local lines  = vim.api.nvim_buf_get_lines(
                0,
                opts.line1 - 1,
                opts.line2,
                false
        )

        for n, line in ipairs(lines) do
                local chars = vim.fn.sort(vim.fn.split(line, [[\zs]]), icase)
                if unique then chars = vim.fn.uniq(chars, icase) end
                if opts.bang then chars = vim.fn.reverse(chars) end
                lines[n] = table.concat(chars)
        end

        vim.api.nvim_buf_set_lines(
                0,
                opts.line1 - 1,
                opts.line2,
                false,
                lines
        )
end, {
        range = true,
        bang = true,
        nargs = "?",
        desc = "Sort characters within each line"
})
