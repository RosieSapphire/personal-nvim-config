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

-- Block pairs: an opener line and a closer line.
--   NORMAL:      empty block below the cursor's line; start typing.
--   VISUAL LINE: opener above the selection, closer below it.
--
-- <leader>ht: HTML/Markdown tag pairs.
--   Attributes work: `div class="x"` -> <div class="x"> ... </div>
-- <leader>mf: Markdown code fence.
--   Language is optional: empty -> plain ```; <Esc> cancels.

local function tag_prompt()
        local ok, input = pcall(vim.fn.input, 'Tag: ')

        if not ok then
                return nil
        end

        -- Tolerate typing `<div>` instead of `div`.
        input = vim.trim(input):gsub('^<', ''):gsub('>$', '')

        if input == '' then
                return nil
        end

        -- The closer only gets the name, never the attributes.
        local name = input:match('^[^%s>]+')

        return '<' .. input .. '>', '</' .. name .. '>'
end

local function fence_prompt()
        -- input() returns '' for both <Esc> and an empty <CR>, so
        -- cancelling returns a raw ESC byte instead, which never
        -- shows up in typed input by accident.
        local ok, lang = pcall(vim.fn.input, {
                prompt       = 'Lang: ',
                cancelreturn = '\27',
        })

        if not ok or lang == '\27' then
                return nil
        end

        return '```' .. vim.trim(lang), '```'
end

local function indent_of(lnum)
        local line = vim.api.nvim_buf_get_lines(
                0, lnum - 1, lnum, false
        )[1]

        return line:match('^%s*')
end

-- `prompt` returns opener, closer (or nil to cancel).
local function block_normal(prompt)
        return function()
                local open, close = prompt()

                if not open then
                        return
                end

                local lnum = vim.fn.line('.')
                local ind  = indent_of(lnum)

                vim.api.nvim_buf_set_lines(0, lnum, lnum, false, {
                        ind .. open,
                        ind,
                        ind .. close,
                })

                -- Land on the middle line, ready to type.
                vim.api.nvim_win_set_cursor(0, { lnum + 2, 0 })
                vim.cmd('startinsert!')
        end
end

local function block_visual_line(prompt)
        return function()
                if vim.fn.mode() ~= 'V' then
                        vim.notify(
                                'Visual Line mode only!',
                                vim.log.levels.WARN
                        )
                        return
                end

                local first = vim.fn.line('v')
                local last  = vim.fn.line('.')

                if first > last then
                        first, last = last, first
                end

                local open, close = prompt()

                if open then
                        local ind = indent_of(first)

                        -- Closer first, so `first` stays valid.
                        vim.api.nvim_buf_set_lines(
                                0, last, last, false, { ind .. close }
                        )
                        vim.api.nvim_buf_set_lines(
                                0, first - 1, first - 1, false,
                                { ind .. open }
                        )
                end

                vim.api.nvim_feedkeys(vim.keycode('<Esc>'), 'n', false)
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

vim.keymap.set('n', '<leader>ht', block_normal(tag_prompt), {
        desc = 'Tag: insert empty tag block below'
})

vim.keymap.set('x', '<leader>ht', block_visual_line(tag_prompt), {
        desc = 'Tag: wrap selected lines'
})

vim.keymap.set('n', '<leader>mf', block_normal(fence_prompt), {
        desc = 'Markdown: insert empty code fence below'
})

vim.keymap.set('x', '<leader>mf', block_visual_line(fence_prompt), {
        desc = 'Markdown: wrap selected lines in a code fence'
})
