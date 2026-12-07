-- This top section is just for basic git version control shit.
local git = require 'rosie.git'

local function git_keymap(cmd, func)
        vim.keymap.set( 'n', '<leader>g' .. cmd, function()
                func()
        end)
end

git_keymap('aa', git.add_all)
git_keymap('ac', git.add_current)
git_keymap('ap', git.add_patch)
git_keymap('bl', git.blame_line)
git_keymap('da', git.diff)
git_keymap('dc', git.diff_current)
git_keymap('cm', git.commit_prompt)
git_keymap('dC', git.diff_cached)
git_keymap('lc', git.log_current)
git_keymap('la', git.log)
git_keymap('mc', git.commit_prompt_amend)
git_keymap('st', git.status)
git_keymap('sh', git.show)
git_keymap('up', git.unstage_patch)
git_keymap('t',  git.tracked)
git_keymap('ut', git.untracked)
git_keymap('us', git.unstage_current)

-- This BOTTOM section however is for some really fucking fun shit~ Basically,
-- there's a way I always fucking do my commit messages for `git` where I
-- create this weird fucking {}-evaluation fuckery in order to encompass every
-- single file used for the commit. Up to this point I've been doing it all by
-- fucking hand. Now, it's *not that bad,* however when it comes to something
-- that is repedative and borderline (if not literally) algorythmic, I see
-- *no* reason to spare the expense of time when I don't *need* to, bitch! >:D

local function wrap(items)
        if #items == 1 then
                return items[1]
        end

        return '{' .. table.concat(items, ',') .. '}'
end

-- 'pinkle.h' -> 'pinkle', 'h'. Dotfiles (.gitignore) and names
-- without a dot (Makefile) have no extension.
local function split_ext(name)
        local stem, ext = name:match('^(.+)%.([^.]+)$')

        if not stem then
                return name, nil
        end

        return stem, ext
end

-- entries: { { path = 'a/b.c', pos = n }, ... }, pos = input order.
-- Returns the brace items for this directory level, in input order.
local function compress(entries)
        local out = {}
        local stems, ext_rank, n_ext = {}, {}, 0
        local stem_list = {}
        local dirs, dir_list = {}, {}

        for _, e in ipairs(entries) do
                local head, rest = e.path:match('^([^/]+)/(.+)$')

                if head then
                        -- Subdirectory: collect, recurse later.
                        if not dirs[head] then
                                dirs[head] = { pos = e.pos, entries = {} }
                                dir_list[#dir_list + 1] = head
                        end

                        table.insert(dirs[head].entries,
                                { path = rest, pos = e.pos })
                else
                        local stem, ext = split_ext(e.path)

                        if not ext then
                                out[#out + 1] = { s = e.path, pos = e.pos }
                        else
                                if not ext_rank[ext] then
                                        n_ext = n_ext + 1
                                        ext_rank[ext] = n_ext
                                end

                                if not stems[stem] then
                                        stems[stem] = { pos = e.pos, exts = {} }
                                        stem_list[#stem_list + 1] = stem
                                end

                                stems[stem].exts[ext] = true
                        end
                end
        end

        -- Stems with the exact same set of extensions share a group,
        -- so {stems}.{exts} expands to exactly those files.
        local groups, group_list = {}, {}

        for _, stem in ipairs(stem_list) do
                local exts = {}

                for ext in pairs(stems[stem].exts) do
                        exts[#exts + 1] = ext
                end

                table.sort(exts, function(a, b)
                        return ext_rank[a] < ext_rank[b]
                end)

                local key = table.concat(exts, '/')

                if not groups[key] then
                        groups[key] = {
                                pos = stems[stem].pos, stems = {}, exts = exts
                        }
                        group_list[#group_list + 1] = groups[key]
                end

                table.insert(groups[key].stems, stem)
        end

        for _, g in ipairs(group_list) do
                table.sort(g.stems)
                out[#out + 1] = {
                        s = wrap(g.stems) .. '.' .. wrap(g.exts),
                        pos = g.pos
                }
        end

        for _, d in ipairs(dir_list) do
                out[#out + 1] = {
                        s = d .. '/' .. wrap(compress(dirs[d].entries)),
                        pos = dirs[d].pos
                }
        end

        table.sort(out, function(a, b) return a.pos < b.pos end)

        local items = {}

        for i, item in ipairs(out) do
                items[i] = item.s
        end

        return items
end

-- Lines of paths -> one brace expression, or nil if no paths.
local function brace_compress(lines)
        local seen, entries = {}, {}

        for _, line in ipairs(lines) do
                local p = line:gsub('^%s+', ''):gsub('%s+$', '')
                        :gsub('^%./', ''):gsub('/+$', '')

                if p ~= '' and not seen[p] then
                        seen[p] = true
                        entries[#entries + 1] = { path = p, pos = #entries + 1 }
                end
        end

        if #entries == 0 then
                return nil
        end

        return wrap(compress(entries))
end

-- <leader>bj: "Brace Join" the selected lines into one expression.
vim.keymap.set('x', '<leader>bj', function()
        local first = vim.fn.line('v')
        local last  = vim.fn.line('.')

        if first > last then
                first, last = last, first
        end

        local lines  = vim.api.nvim_buf_get_lines(0, first - 1, last, false)
        local result = brace_compress(lines)

        if result then
                vim.api.nvim_buf_set_lines(
                        0, first - 1, last, false, { result }
                )
        end

        vim.api.nvim_feedkeys(vim.keycode('<Esc>'), 'n', false)
end, { desc = 'Brace-join selected paths: {a,b}.{h,c}' })

-- insert the staged files ("Staged Braces").
vim.keymap.set('n', '<leader>sb', function()
        local files = vim.fn.systemlist({
                'git', 'diff', '--cached', '--name-only'
        })

        if vim.v.shell_error ~= 0 then
                vim.notify('git failed (not in a repo?)',
                        vim.log.levels.ERROR)
                return
        end

        local result = brace_compress(files)

        if not result then
                vim.notify('Nothing staged.')
                return
        end

        vim.api.nvim_put({ result }, 'c', true, true)
end, { desc = 'Insert staged files as a brace expression' })
