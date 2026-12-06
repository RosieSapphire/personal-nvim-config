------------------------------------------------------------------------------
-- % on a tag's '<' should jump to the matching tag, not to its '>'. I      --
-- mean, for *some* people, maybe it should? To be honest, though, I REALLY --
-- can't think of a SINGLE fucking reason that this doesn't end up being    --
-- INCREDIBLY fucking annoying when you're trying to fucking work, which—to --
-- be fair—is the reason I disabled the fucking thing to begin with! xD     --
------------------------------------------------------------------------------

if vim.b.match_words then
        vim.b.match_words = (vim.b.match_words:gsub('<:>,', '', 1))
end

vim.opt_local.matchpairs:remove('<:>')
