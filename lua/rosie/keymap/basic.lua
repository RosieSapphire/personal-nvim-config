vim.g.mapleader = ' '

local function bind_term_gen_cmd(mv_key, rel_pos_str)
        -------------------------------------------------------------
        -- FIXME: Looks fucken' cringe, but I don't care too much. --
        -------------------------------------------------------------
        if mv_key ~= 'h' and
           mv_key ~= 'j' and
           mv_key ~= 'k' and
           mv_key ~= 'l' and
           mv_key ~= 'c' then
                vim.notify(
                        "ERROR: Bad move_key input: \"" .. mv_key .."\".",
                        vim.log.levels.ERROR
                )
                return
        end

        vim.keymap.set('n', '<leader>t' .. mv_key, function()
                -- Only create a new window if we don't want it in the
                -- window we already have selected in the program.
                if mv_key ~= 'c' then
                        vim.cmd('wincmd n')
                        vim.cmd('wincmd ' .. string.upper(mv_key))
                end

                vim.cmd('terminal')                   -- Spawn the terminal.
                vim.api.nvim_feedkeys('A', 'n', true) -- Enter into it.

                vim.notify(
                        "Created a new terminal window " .. rel_pos_str,
                        vim.log.levels.INFO
                )

                -- Extra step for a _VERY_ specific fucking reason. See, 99%
                -- of what I use NeoVim (or just Vim at all for that matter)
                -- is for fucking coding in C! God's motherfucking language!
                -- Now, the thing about my workflow is that I have code on the
                -- left and then a terminal on the right for compiling and
                -- reading debug log outputs and all that fucken' lovely shit.
                --
                -- The thing about that is, I have an 80-char column bar at
                -- the right of my code thing, and I always perfer to have
                -- that lined up with the edge of my terminal so that I can
                -- maximize space usage for all my motherfucking shit to get
                -- better outputs! >:D
                --
                -- Now, the problem with doing it this retarded-ass fucking
                -- way is that this _only_ works on the screen that I am
                -- currently writing _this_ fucking crap on, so the absolutely
                -- last thing it is is portable.
                --
                -- That being said, it's good enough for me for now, so I'm
                -- not gonna bitch about it too much, and neither should you!
                --
                -- :D <3

                if mv_key ~= 'l' then
                        return
                end

                vim.api.nvim_feedkeys(
                        vim.keycode([[<C-\><C-n><C-w>5>A]]), 'n', true
                )
        end, { desc = "Open new terminal " .. rel_pos_str .. "." })
end

bind_term_gen_cmd('h', 'to the left')
bind_term_gen_cmd('l', 'to the right')
bind_term_gen_cmd('j', 'down below')
bind_term_gen_cmd('k', 'up above')
bind_term_gen_cmd('c', 'in current window')

------------------------------------------------------------------------------
-- It's fucking retarded that Vim doesn't fucking have this already.        --
-- The right side of the screen is most common placement for me at least.   --
------------------------------------------------------------------------------
vim.keymap.set('n', '<C-w>N', '<cmd>wincmd n<CR><cmd>wincmd L<CR>', {
        desc = "Open new window horizontally"
})

vim.keymap.set('n', '<leader>pv', '<cmd>Ex<CR>', {
        desc = "Open Vim's file browser (newrt)."
})

vim.keymap.set({ 'n', 'x' }, '<leader>cp', function()
        vim.api.nvim_feedkeys('"+y', 'n', true)
end, { desc = "Yank some shit into the system's clipboard." })

vim.keymap.set('n', '<leader>mason', '<cmd>Mason<CR>', {
        desc = "Open the Mason window (rarely-used, hence long name)."
})

vim.keymap.set('n', '<leader>lr', '<cmd>registers<CR>', {
        desc = "List contents of all registers."
})

vim.keymap.set('n', '<leader>qo', '<cmd>botright copen<CR>', {
        desc = "Open quickfix window."
})

vim.keymap.set('n', '<leader>qq', '<cmd>cclose<CR>', {
        desc = "Close quickfix window."
})

vim.keymap.set('n', '<leader>so', '<cmd>so<CR>', {
        desc = "Source the current file (used for all *.lua file changes)."
})

vim.keymap.set('n', '<leader>msgo', '<cmd>messages<CR>', {
        desc   = "Bring up the 'message history' menu.",
        silent = true
})

vim.keymap.set('n', '<leader>msgc', '<cmd>messages clear<CR>', {
        desc   = "Clear out the 'message history' menu.",
        silent = true
})

vim.keymap.set('n', '<leader>pwd', '<cmd>pwd<CR>', {
        desc   = "Print out the user's current working directory.",
        silent = true
})

vim.keymap.set('n', '<leader>w', '<cmd>write<CR>', {
        desc   = "Write open buffer to its respective file (if applicable).",
        silent = true
})

-- <leader>vs: `:set` from two prompts. The value works like `:set`:
--   ?  show it      &  reset to its default      !  toggle an on/off
-- On/off options also take on, off, true, false, yes, no, 1 or 0.
-- <Tab> completes both prompts just like `:set fi<Tab>` and
-- `:set ft=<Tab>` do, and only in these two prompts.
local function prompt(label, completion)
        -- input() returns '' for both <Esc> and an empty <CR>, so
        -- cancelling returns a raw ESC byte instead.
        local ok, input = pcall(vim.fn.input, {
                prompt       = label,
                completion   = completion,
                cancelreturn = '\27',
        })

        if not ok or input == '\27' then
                return nil
        end

        return input
end

-- Values for the option being set, the same list `:set ft=<Tab>` shows.
-- input() takes a completion function by name, so this one is Vimscript.
vim.cmd([[
function! RosieSetValueComplete(lead, line, pos) abort
        let l:cmd = 'set ' .. g:rosie_set_option .. '=' .. a:lead
        return getcompletion(l:cmd, 'cmdline')
endfunction
]])

local on_off = {
        on  = true,  ['true']  = true,  yes = true,  ['1'] = true,
        off = false, ['false'] = false, no  = false, ['0'] = false,
}

local type_hint = {
        boolean = 'on or off',
        number  = 'a number',
        string  = 'text',
}

-- scope: nil for :set, 'local' for :setlocal.
local function set_option(scope)
        local opts  = scope and { scope = scope } or {}
        local tag   = scope and (' [' .. scope .. ']') or ''
        local label = 'Option' .. tag .. ': '

        local name = prompt(label, 'option')
        if not name or vim.trim(name) == '' then
                return
        end

        local found, info = pcall(
                vim.api.nvim_get_option_info2, vim.trim(name), {}
        )
        if not found then
                vim.notify(
                        "No option named '" .. vim.trim(name) .. "'.",
                        vim.log.levels.ERROR
                )
                return
        end

        -- The full name, so `tw` reports as `textwidth`.
        name = info.name

        -- :setlocal on a global-only option silently sets it everywhere.
        if scope == 'local' and info.scope == 'global' then
                vim.notify(
                        name .. ' is global-only (no local value); use <leader>vs.',
                        vim.log.levels.WARN
                )
                return
        end

        vim.g.rosie_set_option = name

        local input = prompt(
                name .. tag .. ' (? shows, & resets) = ',
                'customlist,RosieSetValueComplete'
        )
        if not input then
                return
        end

        local current = vim.api.nvim_get_option_value(name, opts)
        local value

        if input == '?' then
                vim.notify(name .. ' is ' .. vim.inspect(current) .. '.')
                return
        elseif input == '&' then
                value = info.default
        elseif input == '!' then
                if info.type ~= 'boolean' then
                        vim.notify(
                                "'!' only toggles on/off options.",
                                vim.log.levels.ERROR
                        )
                        return
                end

                value = not current
        elseif info.type == 'boolean' then
                value = on_off[input:lower()]
        elseif info.type == 'number' then
                value = tonumber(input)
        else
                value = input
        end

        if value == nil then
                vim.notify(
                        ("'%s' won't work: %s takes %s."):format(
                                input, name, type_hint[info.type]
                        ),
                        vim.log.levels.ERROR
                )
                return
        end

        local ok, err = pcall(vim.api.nvim_set_option_value, name, value, opts)
        if not ok then
                vim.notify(err, vim.log.levels.ERROR)
                return
        end

        local shown = vim.inspect(value)
        if input == '&' then
                shown = 'its default, ' .. shown
        end

        local where = scope and (' ' .. scope .. 'ly') or ''
        vim.notify('Set ' .. name .. where .. ' to ' .. shown .. '.')
end

vim.keymap.set('n', '<leader>vs', set_option, {
        desc = 'Set or show an option, with :set-style values.',
})

vim.keymap.set('n', '<leader>vls', function()
        set_option('local')
end, { desc = 'Set or show an option locally, like :setlocal.' })

vim.keymap.set('n', '<leader>vgs', function()
        set_option('global')
end, { desc = 'Set or show an option globally, like :setglobal.' })

-- <leader>cn: put the bytes `g8` shows for the character under the
-- cursor (UTF-8, in hex: `A` -> 41, `é` -> c3 a9) right after it.
vim.keymap.set('n', '<leader>cn', function()
        local bytes = vim.trim(vim.fn.execute('normal! g8'))

        vim.api.nvim_put({ bytes }, 'c', true, true)
end, { desc = 'Put the g8 bytes of the char under the cursor after it.' })
