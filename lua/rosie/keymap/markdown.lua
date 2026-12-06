-- Markdown wrap operator: one code path for Normal (iw/iW) and
-- Visual, built on g@ / 'operatorfunc' so `.` repeats the last wrap.

local pending_mark = '*'

-- Called by g@ with the motion type: 'char', 'line' or 'block'.
function _G.RosieMarkdownWrap(motion)
        -- Characterwise ONLY (iw, iW, or a v-mode selection).
        if motion ~= 'char' then
                return
        end

        local first = vim.api.nvim_buf_get_mark(0, '[')
        local last  = vim.api.nvim_buf_get_mark(0, ']')

        local sr, sc = first[1] - 1, first[2]
        local er, ec = last[1] - 1, last[2]

        -- '] points at the last character's first byte;
        -- nvim_buf_set_text() wants an exclusive byte offset.
        local line = vim.api.nvim_buf_get_lines(
                0, er, er + 1, false
        )[1]

        local char = vim.fn.strcharpart(line:sub(ec + 1), 0, 1)

        ec = math.min(ec + #char, #line)

        -- Closing mark first, so the opening offset stays valid
        -- when both ends are on the same line. No registers touched.
        vim.api.nvim_buf_set_text(0, er, ec, er, ec, { pending_mark })
        vim.api.nvim_buf_set_text(0, sr, sc, sr, sc, { pending_mark })
end

local function wrap(mark, textobj)
        return function()
                pending_mark = mark
                vim.o.operatorfunc = 'v:lua.RosieMarkdownWrap'
                return 'g@' .. textobj
        end
end

local styles = {
        { key = 'i', mark = '*',   name = 'italic' },
        { key = 'b', mark = '**',  name = 'bold' },
        { key = 'B', mark = '***', name = 'bold italic' },
        { key = 't', mark = '`',   name = 'inline code' },
}

for _, s in ipairs(styles) do
        vim.keymap.set('x', '<leader>m' .. s.key, wrap(s.mark, ''), {
                expr = true,
                desc = 'Markdown: ' .. s.name,
        })

        vim.keymap.set('n', '<leader>m' .. s.key, wrap(s.mark, 'iw'), {
                expr = true,
                desc = 'Markdown: ' .. s.name .. ' (word)',
        })

        vim.keymap.set('n', '<leader>M' .. s.key, wrap(s.mark, 'iW'), {
                expr = true,
                desc = 'Markdown: ' .. s.name .. ' (WORD)',
        })
end
