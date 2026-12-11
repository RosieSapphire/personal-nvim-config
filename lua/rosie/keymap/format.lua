local M = {}

local format_filetypes = {
        c = true,
        cpp = true,
        objc = true,
        objcpp = true,
        cuda = true,
}

local function format_filename(buf)
        local name = vim.api.nvim_buf_get_name(buf)
        if name ~= '' then
                return name
        end

        -- For an unnamed C buffer, locate .clang-format relative to :pwd.
        local ext = vim.bo[buf].filetype == 'c' and '.c' or '.cpp'
        return vim.fn.getcwd() .. '/__nvim_unsaved' .. ext
end

local function split_output(text)
        -- Neovim stores lines without newline terminators.  Remove *only*
        -- the final terminator; keep intentional blank lines and whitespace.
        if text:sub(-1) == '\n' then
                text = text:sub(1, -2)
        end
        return vim.split(text, '\n', { plain = true })
end

local function replace_changed_lines(buf, old, new)
        local first = 0
        while first < #old and first < #new and old[first + 1] == new[first + 1] do
                first = first + 1
        end
        if first == #old and first == #new then
                return false
        end

        local last = 0
        while last < #old - first and last < #new - first
                and old[#old - last] == new[#new - last] do
                last = last + 1
        end

        local replacement = {}
        for i = first + 1, #new - last do
                replacement[#replacement + 1] = new[i]
        end

        vim.api.nvim_buf_set_lines(buf, first, #old - last, false, replacement)
        return true
end

-- Return false on any failure.  In particular, <leader>fw must never save
-- a buffer when formatting failed or timed out.
function M.format_current_buffer()
        local buf = vim.api.nvim_get_current_buf()
        if vim.bo[buf].buftype ~= '' or not vim.bo[buf].modifiable then
                vim.notify('This buffer is not an editable file.', vim.log.levels.WARN)
                return false
        end
        if not format_filetypes[vim.bo[buf].filetype] then
                vim.notify('clang-format is only enabled for C-family buffers.', vim.log.levels.WARN)
                return false
        end
        if vim.fn.executable('clang-format') == 0 then
                vim.notify('clang-format executable not found.', vim.log.levels.ERROR)
                return false
        end

        local old = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        local input = table.concat(old, '\n')
        if vim.bo[buf].endofline then
                input = input .. '\n'
        end

        -- argv is passed directly, without invoking Fish/Bash or requiring
        -- quoting of filenames containing spaces, quotes, etc.
        local cmd = {
                'clang-format',
                '--assume-filename=' .. format_filename(buf),
                '--style=file',
                '--fallback-style=none',
        }
        local started, proc = pcall(vim.system, cmd, { stdin = input, text = true })
        if not started then
                vim.notify('Unable to start clang-format: ' .. tostring(proc), vim.log.levels.ERROR)
                return false
        end

        local result = proc:wait(15000)
        if result.code ~= 0 then
                local problem = result.code == 124 and 'clang-format timed out'
                        or ('clang-format failed (exit ' .. result.code .. ')')
                local details = (result.stderr or ''):gsub('%s+$', '')
                if details ~= '' then
                        problem = problem .. ':\n' .. details
                end
                vim.notify(problem, vim.log.levels.ERROR)
                return false
        end

        local new = split_output(result.stdout or '')
        local win = vim.api.nvim_get_current_win()
        local view = vim.fn.winsaveview()
        local changed = replace_changed_lines(buf, old, new)
        if changed and vim.api.nvim_win_is_valid(win)
                and vim.api.nvim_win_get_buf(win) == buf then
                pcall(vim.fn.winrestview, view)
        end

        if not changed then
                vim.notify('No changes after clang-format.', vim.log.levels.INFO)
        end
        return true
end

function M.format_and_write_current_buffer()
        local buf = vim.api.nvim_get_current_buf()
        if vim.bo[buf].buftype ~= '' or not vim.bo[buf].modifiable then
                vim.notify('This buffer cannot be saved as a normal file.', vim.log.levels.WARN)
                return false
        end

        -- Skipping an inapplicable formatter is NOT a save failure.
        -- Formatting errors in C-family buffers, however, stop the write.
        if format_filetypes[vim.bo[buf].filetype] then
                if not M.format_current_buffer() then
                        return false
                end
        end

        if vim.bo[buf].modified then
                local ok, err = pcall(vim.cmd, 'write')
                if not ok then
                        vim.notify('Unable to save buffer: ' .. tostring(err), vim.log.levels.ERROR)
                        return false
                end
        end
        return true
end

vim.keymap.set('n', '<leader>fr', M.format_current_buffer, {
        desc = 'Format C-family buffer with clang-format',
})
vim.keymap.set('n', '<leader>fw', M.format_and_write_current_buffer, {
        desc = 'Format C-family buffer when applicable, then save',
})

-- These deliberate text wrappers are not replaced by native comment toggles:
-- they also provide parenthesization with your existing keybindings.
local function encase_current_line(left, right)
        local line = vim.api.nvim_get_current_line()
        local indent = line:match('^%s*') or ''
        local content = line:sub(#indent + 1)
        vim.api.nvim_set_current_line(indent .. left .. content .. right)
end

local function escape_lua_pattern(str)
        return str:gsub('([^%w])', '%%%1')
end

local function unencase_current_line(left, right)
        local line = vim.api.nvim_get_current_line()
        local pattern = '^(%s*)' .. escape_lua_pattern(left)
                .. '(.-)' .. escape_lua_pattern(right) .. '%s*$'
        local updated = line:gsub(pattern, '%1%2')
        if updated ~= line then
                vim.api.nvim_set_current_line(updated)
        end
end

vim.keymap.set('n', ',ec', function() encase_current_line('/* ', ' */') end)
vim.keymap.set('n', ',ep', function() encase_current_line('(', ')') end)
vim.keymap.set('n', ',uc', function() unencase_current_line('/* ', ' */') end)
vim.keymap.set('n', ',up', function() unencase_current_line('(', ')') end)

-- Surround: wrap text in a typed string, or take one back off.
--   <leader>a{motion} / Visual <leader>a   wrap    ("Surround:")
--   <leader>d{motion} / Visual <leader>d   remove  ("Unsurround:")
--   <leader>A          empty opener/closer block below the cursor
--   <leader>ht         empty tag block below; `div` or `<div>` both work
--   Visual <leader>ht  wrap the selection in a tag
--   <leader>mf         empty code fence below ("Lang:" may be empty)
--   Visual <leader>mf  wrap the selection in a code fence
-- Characterwise: <open>text<close>. Linewise (V, ip, j...): the opener
-- and closer get their own lines. `.` repeats without asking again.
-- <leader>d finds the marks just outside the motion (iw, i( ...) or at
-- its very ends (iW, a( ...). If the motion only covers marks (`iw`
-- on `**` or `(`), it uses the whole WORD. Tags match any attributes.
--
-- What the closer becomes:
--   open | close         exactly those two (the escape hatch)
--   ( [ { < « “ ‘ 「     mirrored and reversed: `([` -> `])`
--   ) ] } > » ” ’ 」     the same pairs, typed from the closing side
--   foo( ${ \( --[[      just the brackets: ) } \) ]]
--   <div class="x">      </div>
--   ```c ~~~             ``` ~~~ (code fences)
--   /** <!--             */ -->
--   ** _* ~~ ` $ /* (*   same marks, reversed: *_ */ *)
--   letters or digits    the same string on both sides
-- Spaces count: `( ` gives `( text )`.

local pairs_of = {
        ['('] = ')', ['['] = ']', ['{'] = '}', ['<'] = '>',
        ['«'] = '»', ['‹'] = '›', ['“'] = '”', ['‘'] = '’',
        ['「'] = '」', ['『'] = '』', ['【'] = '】',
}

local special_closers = {
        ['/**']  = '*/',
        ['<!--'] = '-->',
}

local closing = {}

for open, close in pairs(pairs_of) do
        closing[close] = open
end

-- `)` -> `(`, `])` -> `([`; nil unless every character closes a pair.
local function opener_for(core)
        local list = vim.fn.split(core, [[\zs]])
        local out  = {}

        for i = #list, 1, -1 do
                if not closing[list[i]] then
                        return nil
                end

                out[#out + 1] = closing[list[i]]
        end

        return table.concat(out)
end

local function mirror_reversed(list, from)
        local out = {}

        for i = #list, from, -1 do
                out[#out + 1] = pairs_of[list[i]] or list[i]
        end

        return table.concat(out)
end

local function closer_for(core)
        if special_closers[core] then
                return special_closers[core]
        end

        local fence = core:match('^(```+)') or core:match('^(~~~+)')
        if fence then
                return fence
        end

        -- The tag's closer only gets the name, never the attributes.
        local name = core:match('^<(%a[%w:._-]*)[^<>]*>$')
        if name then
                return '</' .. name .. '>'
        end

        -- Opening brackets at the end, after something else.
        local list = vim.fn.split(core, [[\zs]])
        local n    = #list

        while n > 0 and pairs_of[list[n]] do
                n = n - 1
        end

        if n > 0 and n < #list then
                local close = mirror_reversed(list, n + 1)

                if list[n] == '\\' then
                        close = '\\' .. close
                end

                return close
        end

        if core:find('%w') then
                return core
        end

        return mirror_reversed(list, 1)
end

local function surround_pair(input)
        local open, close = input:match('^(.-) | (.*)$')
        if open then
                return open, close
        end

        local lead, core, trail = input:match('^(%s*)(.-)(%s*)$')
        if core == '' then
                return nil
        end

        -- Typed from the closing side: `)` means `(` ... `)`.
        local opener = opener_for(core)
        if opener then
                return lead .. opener .. trail,
                        trail:reverse() .. core .. lead:reverse()
        end

        return input, trail:reverse() .. closer_for(core) .. lead:reverse()
end

local function ask(label)
        -- input() returns '' for both <Esc> and an empty <CR>, so
        -- cancelling returns a raw ESC byte instead.
        local ok, input = pcall(vim.fn.input, {
                prompt       = label,
                cancelreturn = '\27',
        })

        if not ok or input == '\27' or input == '' then
                return nil
        end

        return input
end

local function ask_pair(label)
        local input = ask(label)
        if not input then
                return nil
        end

        return surround_pair(input)
end

local function ask_tag()
        local input = ask('Tag: ')
        if not input then
                return nil
        end

        -- Tolerate typing `<div>` instead of `div`.
        input = vim.trim(input):gsub('^<', ''):gsub('>$', '')
        if input == '' then
                return nil
        end

        return surround_pair('<' .. input .. '>')
end

local function ask_fence()
        -- Unlike the others, an empty answer is fine: a plain ``` fence.
        local ok, lang = pcall(vim.fn.input, {
                prompt       = 'Lang: ',
                cancelreturn = '\27',
        })

        if not ok or lang == '\27' then
                return nil
        end

        return '```' .. vim.trim(lang), '```'
end

local function get_line(lnum)
        return vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
end

local function indent_of(lnum)
        return get_line(lnum):match('^%s*')
end

-- '] points at the last character's first byte; this returns the
-- exclusive byte offset just past that character.
local function end_col(lnum, col)
        local line = get_line(lnum)
        local char = vim.fn.strcharpart(line:sub(col + 1), 0, 1)

        return math.min(col + #char, #line)
end

-- 0-based start and exclusive end of the WORD around byte `col`.
local function word_bounds(line, col)
        local s, e = col, col

        while s > 0 and not line:sub(s, s):find('%s') do
                s = s - 1
        end

        while e < #line and not line:sub(e + 1, e + 1):find('%s') do
                e = e + 1
        end

        return s, e
end

-- True if every character of `text` is part of the marks.
local function marks_only(text, open, close)
        if text == '' then
                return false
        end

        for _, c in ipairs(vim.fn.split(text, [[\zs]])) do
                if not (open .. close):find(c, 1, true) then
                        return false
                end
        end

        return true
end

local function tag_name(open)
        return vim.trim(open):match('^<(%a[%w:._-]*)[^<>]*>$')
end

-- Byte length of the opener at the start (or, with at_end, the end)
-- of `text`, or nil. A tag opener matches with any attributes.
local function opener_len(text, open, at_end)
        local name = tag_name(open)

        if not name then
                local hit = at_end and text:sub(-#open) or text:sub(1, #open)

                return hit == open and #open or nil
        end

        name = name:gsub('%p', '%%%0')

        local tags = {
                '<' .. name .. '>',
                '<' .. name .. '%s[^<>]*>',
        }

        for _, tag in ipairs(tags) do
                local hit = text:match(at_end and tag .. '$' or '^' .. tag)

                if hit then
                        return #hit
                end
        end

        return nil
end

local function add(motion, open, close)
        local first = vim.api.nvim_buf_get_mark(0, '[')
        local last  = vim.api.nvim_buf_get_mark(0, ']')

        if motion == 'line' then
                local ind = indent_of(first[1])

                -- Closer first, so `first` stays valid.
                vim.api.nvim_buf_set_lines(
                        0, last[1], last[1], false,
                        { ind .. vim.trim(close) }
                )
                vim.api.nvim_buf_set_lines(
                        0, first[1] - 1, first[1] - 1, false,
                        { ind .. vim.trim(open) }
                )
                return true
        end

        local sr, sc = first[1] - 1, first[2]
        local er, ec = last[1] - 1, end_col(last[1], last[2])

        -- Closer first, so the opener's offset stays valid
        -- when both ends are on the same line.
        vim.api.nvim_buf_set_text(0, er, ec, er, ec, { close })
        vim.api.nvim_buf_set_text(0, sr, sc, sr, sc, { open })
        return true
end

local function remove_lines(top, bottom)
        -- Bottom first, so `top` stays valid.
        vim.api.nvim_buf_set_lines(0, bottom - 1, bottom, false, {})
        vim.api.nvim_buf_set_lines(0, top - 1, top, false, {})
end

local function remove(motion, open, close)
        local first = vim.api.nvim_buf_get_mark(0, '[')
        local last  = vim.api.nvim_buf_get_mark(0, ']')

        if motion == 'line' then
                local f, l = first[1], last[1]

                local fence = vim.trim(open):match('^(```+)')
                        or vim.trim(open):match('^(~~~+)')

                local function is_open(lnum)
                        local line = vim.trim(get_line(lnum) or '')

                        -- A fence opener can carry a language: ```c
                        if fence then
                                local rest = line:sub(#fence + 1)

                                return line:sub(1, #fence) == fence
                                        and rest:sub(1, 1) ~= fence:sub(1, 1)
                        end

                        return opener_len(line, vim.trim(open)) == #line
                end

                local function is_close(lnum)
                        local line = vim.trim(get_line(lnum) or '')

                        return line == vim.trim(close)
                end

                -- Inside: the opener and closer lines are in the motion.
                if f < l and is_open(f) and is_close(l) then
                        remove_lines(f, l)
                        return true
                end

                -- Around: they sit just above and below it.
                if f > 1 and is_open(f - 1) and is_close(l + 1) then
                        remove_lines(f - 1, l + 1)
                        return true
                end

                return false
        end

        local sr, sc = first[1] - 1, first[2]
        local er, ec = last[1] - 1, end_col(last[1], last[2])
        local top    = get_line(first[1])
        local bottom = get_line(last[1])

        -- `iw` on the marks themselves only grabs the marks (`**`, `(`),
        -- so work on the whole WORD around them instead.
        if sr == er and marks_only(top:sub(sc + 1, ec), open, close) then
                sc, ec = word_bounds(top, sc)
        end

        -- Inside: the motion covers the marks too (iW, a( ...).
        local n = opener_len(top:sub(sc + 1), open)

        if n and bottom:sub(1, ec):sub(-#close) == close
                and (sr < er or ec - sc >= n + #close) then
                vim.api.nvim_buf_set_text(0, er, ec - #close, er, ec, {})
                vim.api.nvim_buf_set_text(0, sr, sc, sr, sc + n, {})
                return true
        end

        -- Around: the marks sit just outside it (iw, i( ...).
        n = opener_len(top:sub(1, sc), open, true)

        if n and bottom:sub(ec + 1, ec + #close) == close then
                vim.api.nvim_buf_set_text(0, er, ec, er, ec + #close, {})
                vim.api.nvim_buf_set_text(0, sr, sc - n, sr, sc, {})
                return true
        end

        return false
end

local wrap_op = {
        name  = 'Surround',
        ask   = function() return ask_pair('Surround: ') end,
        apply = add,
}

local unwrap_op = {
        name  = 'Unsurround',
        ask   = function() return ask_pair('Unsurround: ') end,
        apply = remove,
}

local tag_op = {
        name  = 'Tag',
        ask   = ask_tag,
        apply = add,
}

local fence_op = {
        name  = 'Fence',
        ask   = ask_fence,
        apply = add,
}

local current = wrap_op

-- Called by g@ with the motion type: 'char', 'line' or 'block'.
function _G.RosieSurroundOp(motion)
        local op = current

        -- Ask only on a fresh keypress; `.` reuses the last answer.
        if op.fresh then
                op.fresh = false
                op.open, op.close = op.ask()
        end

        if not op.open then
                return
        end

        if motion == 'block' then
                vim.notify(
                        op.name .. ': blockwise is not supported.',
                        vim.log.levels.WARN
                )
                return
        end

        if not op.apply(motion, op.open, op.close) then
                vim.notify(
                        ('%s: no %s…%s there.'):format(
                                op.name, op.open, op.close
                        ),
                        vim.log.levels.ERROR
                )
        end
end

local function operator(op)
        return function()
                op.fresh = true
                current  = op
                vim.o.operatorfunc = 'v:lua.RosieSurroundOp'
                return 'g@'
        end
end

local function block_below(ask_fn)
        return function()
                local open, close = ask_fn()
                if not open then
                        return
                end

                local lnum = vim.fn.line('.')
                local ind  = indent_of(lnum)

                vim.api.nvim_buf_set_lines(0, lnum, lnum, false, {
                        ind .. vim.trim(open),
                        ind,
                        ind .. vim.trim(close),
                })

                -- Land on the middle line, ready to type.
                vim.api.nvim_win_set_cursor(0, { lnum + 2, 0 })
                vim.cmd('startinsert!')
        end
end

vim.keymap.set({ 'n', 'x' }, '<leader>a', operator(wrap_op), {
        expr = true,
        desc = 'Surround: wrap {motion}/selection in a typed string',
})

vim.keymap.set({ 'n', 'x' }, '<leader>d', operator(unwrap_op), {
        expr = true,
        desc = 'Unsurround: remove a typed string around {motion}',
})

vim.keymap.set('n', '<leader>A', block_below(wrap_op.ask), {
        desc = 'Surround: empty opener/closer block below',
})

vim.keymap.set('n', '<leader>ht', block_below(ask_tag), {
        desc = 'Tag: insert empty tag block below',
})

vim.keymap.set('x', '<leader>ht', operator(tag_op), {
        expr = true,
        desc = 'Tag: wrap selection in a tag',
})

vim.keymap.set('n', '<leader>mf', block_below(ask_fence), {
        desc = 'Fence: insert empty code fence below',
})

vim.keymap.set('x', '<leader>mf', operator(fence_op), {
        expr = true,
        desc = 'Fence: wrap selection in a code fence',
})

return M
