-- <leader>sw: every swear in the current buffer, listed in quick-fix.

-- Matched anywhere inside a word: motherfucking, shit-fucking, pissed.
local SWEAR_PARTS = { 'fuck', 'shit', 'bitch', 'piss', 'damn', 'bastard' }

-- Whole words only, so class, cockpit and Scunthorpe stay clean.
local SWEAR_WORDS = {
        'ass(es|hole|holes)?', 'dick(s|head)?', 'cock(s|suck\\w*)?', 'cunts?'
}

local SWEAR_PAT = [[\v\c<\w*(]] .. table.concat(SWEAR_PARTS, '|')
        .. [[)\w*>|<(]] .. table.concat(SWEAR_WORDS, '|') .. [[)>]]

local function swear_list()
        local buf     = vim.api.nvim_get_current_buf()
        local matches = vim.fn.matchbufline(buf, SWEAR_PAT, 1, '$')

        if #matches == 0 then
                vim.notify('No swears found. Who even are you?')
                return
        end

        local items, lines = {}, {}

        for _, m in ipairs(matches) do
                items[#items + 1] = {
                        bufnr = buf,
                        lnum  = m.lnum,
                        col   = m.byteidx + 1,
                        text  = m.text,
                }
                lines[m.lnum] = true
        end

        local title = string.format('Swears: %d on %d lines',
                #matches, vim.tbl_count(lines))

        vim.fn.setqflist({}, ' ', { title = title, items = items })
        vim.cmd('botright copen')
        vim.notify(title)
end

vim.keymap.set('n', '<leader>sw', swear_list, {
        desc = 'List swears in current buffer (quick-fix)'
})

-- <leader>sf: jump to the word under the cursor (or the selection) in your
-- spell file, i.e. the list `zg` adds words to.
local function spellfile_path()
        local first = vim.split(vim.o.spellfile, ',', { plain = true })[1]

        if first and first ~= '' then
                return vim.fn.expand(first)
        end

        -- Empty 'spellfile': where `zg` creates one by default.
        local lang = vim.split(vim.o.spelllang, ',', { plain = true })[1]
                :match('^[^_]+')

        return vim.fn.stdpath('config') .. '/spell/' .. lang
                .. '.' .. vim.o.encoding .. '.add'
end

local function find_in_spellfile(word)
        local path = spellfile_path()

        if vim.fn.filereadable(path) == 0 then
                vim.notify('No spell file yet: ' .. path, vim.log.levels.WARN)
                return
        end

        local lines = vim.fn.readfile(path)
        local hit

        -- Exact match first, then any case. Entries can have flags
        -- after a '/', like "word/!" from `zw`.
        for pass = 1, 2 do
                for i, line in ipairs(lines) do
                        local entry = line:match('^([^/]*)')

                        if (pass == 1 and entry == word)
                                or (pass == 2 and entry:lower() == word:lower()) then
                                hit = i
                                break
                        end
                end

                if hit then
                        break
                end
        end

        if not hit then
                vim.notify('"' .. word .. '" is not in ' .. path)
                return
        end

        vim.cmd('split ' .. vim.fn.fnameescape(path))
        vim.api.nvim_win_set_cursor(0, { hit, 0 })
end

vim.keymap.set('n', '<leader>sf', function()
        local word = vim.fn.expand('<cword>')

        if word ~= '' then
                find_in_spellfile(word)
        end
end, { desc = 'Find word under cursor in spell file' })

vim.keymap.set('x', '<leader>sf', function()
        local text = table.concat(vim.fn.getregion(
                vim.fn.getpos('v'), vim.fn.getpos('.'),
                { type = vim.fn.mode() }
        ), ' ')

        -- Leave Visual mode now, before switching windows.
        vim.api.nvim_feedkeys(vim.keycode('<Esc>'), 'nx', false)

        text = vim.trim(text)

        if text ~= '' then
                find_in_spellfile(text)
        end
end, { desc = 'Find selection in spell file' })
