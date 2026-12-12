-- Undo Persistence --
local undodir = vim.fn.stdpath('state') .. '/undo'

vim.fn.mkdir(undodir, 'p')
vim.opt.undofile = true
vim.opt.undodir  = undodir

-- Lines & Numbers --
vim.opt.number         = true
vim.opt.relativenumber = true
vim.opt.wrap           = true

-- Tabs --
vim.opt.expandtab   = true -- Cringe imo, but it makes files more consistent
vim.opt.tabstop     = 8
vim.opt.softtabstop = 8
vim.opt.shiftwidth  = 8
vim.opt.smartindent = false -- Keep off; FUCKS UP textwidth-based formatting!
vim.opt.autoindent  = true

-- Columns --
vim.opt.scrolloff   = 8
vim.opt.signcolumn  = 'yes' -- Figure out what this does
vim.opt.colorcolumn = '78'
vim.opt.textwidth   = 78

-- Configuration --
vim.opt.formatoptions = 'jcroqlnt';
vim.opt.formatlistpat = [[^\s*\d\+[\]:.)}]\s\+]];
vim.opt.grepformat    = '%f:%l:%c:%m';

-- Diagnostics --
vim.diagnostic.config({
        virtual_text = false,
        signs        = true,
        underline    = true,
        float = { border = 'rounded', focusable = false }
})

local diagnostic_group = vim.api.nvim_create_augroup('RosieDiagnostics', { clear = true })
vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        group = diagnostic_group,
        pattern  = '*',
        callback = function()
                vim.diagnostic.open_float(nil, { focus = false })
        end
})

-- Etc --
vim.opt.updatetime = 250
vim.opt.cinoptions:append({':0'})

-- Overwrite original shitty fucking quickfix menu formatting.
function _G.quickfix_custom_format(info)
        local qflist = vim.fn.getqflist({ id = info.id, items = 0, title = 0 })
        local lines = {}

        if qflist.title ~= 'Buffers' then
                return nil
        end

        for i = info.start_idx, info.end_idx do
                local item = qflist.items[i]

                local long_name = vim.api.nvim_buf_get_name(item.bufnr)
                if long_name == '' then
                        long_name = '[No Name]'
                end

                local formatted
                local short_name = long_name
                if short_name == 'bash' then
                        short_name = '[Terminal]'
                end

                if long_name ~= '[No Name]' then
                        short_name = vim.fn.fnamemodify(short_name, ':t')
                        if short_name == 'bash' then
                                short_name = '[TERMINAL]'
                        end
                        formatted = string.format(
                                '%d: \"%s\" [ln: %d | abs: %s]',
                                item.bufnr,
                                short_name,
                                item.lnum,
                                long_name
                        )
                else
                        formatted = string.format(
                                '%d: %s',
                                item.bufnr,
                                long_name -- Should just be '[No Name]'. lel
                        )
                end

                table.insert(lines, formatted)
        end

        return lines
end

vim.o.quickfixtextfunc = '{info -> v:lua.quickfix_custom_format(info)}'

-- Spell checking, with Neovim's built-in English word list. In code,
-- only comments get checked (Tree-sitter for C/Lua, syntax elsewhere).
-- Your own words live in spell/en.utf-8.add in this repo: `zg` adds
-- one, or edit the file by hand and save it. It's live right away.
local spell_dir = vim.fn.stdpath('config') .. '/spell'
local spell_add = spell_dir .. '/en.utf-8.add'

vim.fn.mkdir(spell_dir, 'p')

-- Neovim reads a compiled copy (en.utf-8.add.spl) of the word list, so
-- rebuild it whenever the text file is newer: hand edits, git pulls.
local function rebuild_spell_add()
        local spl = spell_add .. '.spl'

        if vim.fn.filereadable(spell_add) == 1
                and vim.fn.getftime(spell_add) >= vim.fn.getftime(spl) then
                vim.cmd.mkspell({
                        args = { spell_add },
                        bang = true,
                        mods = { silent = true },
                })
        end
end

rebuild_spell_add()

vim.opt.spelllang     = 'en_us'
vim.opt.spellfile     = spell_add
-- FIXME: Seems to be a bit buggy, unfortunately. :/
-- vim.opt.spelloptions  = 'camel' -- `fooBar` is checked as `foo` + `Bar`.
vim.opt.spellcapcheck = ''      -- Lowercase sentence starts are fine.

vim.api.nvim_create_autocmd('BufWritePost', {
        pattern  = 'en.utf-8.add',
        callback = function()
                rebuild_spell_add()

                -- Every open window reloads the word list.
                for _, win in ipairs(vim.api.nvim_list_wins()) do
                        vim.api.nvim_win_call(win, function()
                                vim.cmd('let &l:spelllang = &l:spelllang')
                        end)
                end
        end,
})

-- Where spelling is on.
vim.api.nvim_create_autocmd('FileType', {
        pattern  = {
                'c', 'cpp', 'lua', 'make', 'sh', 'fish',
                'markdown', 'text', 'gitcommit',
        },
        callback = function()
                vim.opt_local.spell = true
        end,
})

-- Splitting copies spell to the new window, so a terminal, quick-fix list or
-- help window opened from a code window would inherit it. Special buffers
-- (any 'buftype') never get spelling.
vim.api.nvim_create_autocmd({ 'TermOpen', 'BufWinEnter', 'FileType' }, {
        callback = function()
                if vim.bo.buftype ~= '' then
                        vim.opt_local.spell = false
                end
        end,
})

-- Make sure that blank motherfucking files *also* have this fucking shit on
-- by default. Terminals, quick-fix, help, etc.—however—are left alone.
vim.api.nvim_create_autocmd('BufWinEnter', {
        callback = function()
                if vim.bo.buftype == '' and vim.bo.filetype == '' then
                        vim.opt_local.spell = true
                end
        end,
})

-- Misspellings get a green undercurl, kept across colorscheme changes.
local function spell_colors()
        vim.api.nvim_set_hl(0, 'SpellBad', {
                undercurl = true,
                sp        = '#9ccc65',
        })
end

spell_colors()
vim.api.nvim_create_autocmd('ColorScheme', { callback = spell_colors })

vim.keymap.set('n', '<leader>sp', function()
        local on = not vim.opt_local.spell:get()

        vim.opt_local.spell = on
        vim.notify('Spell ' .. (on and 'on' or 'off'))
end, { desc = 'Toggle spell checking in this window' })

vim.keymap.set('n', '<leader>se', function()
        -- Whatever 'spell-file' says (its first entry), not a fixed path.
        local file = vim.split(vim.o.spellfile, ',')[1]

        if file == '' then
                vim.notify("'spell-file' isn't set.", vim.log.levels.ERROR)
                return
        end

        vim.cmd('edit ' .. vim.fn.fnameescape(file))
end, { desc = 'Edit your spell word list.' })
