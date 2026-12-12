-- kanagawa options:
require('kanagawa').setup({
    compile = false,             -- enable compiling the colorscheme
    undercurl = false,            -- enable undercurls
    commentStyle = { italic = false },
    functionStyle = {},
    keywordStyle = { italic = false },
    statementStyle = { bold = false },
    typeStyle = {},
    transparent = false,         -- do not set background color
    dimInactive = false,         -- dim inactive window `:h hl-NormalNC`
    terminalColors = true,       -- define vim.g.terminal_color_{0,17}
    colors = {                   -- add/modify theme and palette colors
        palette = {},
        theme = { wave = {}, lotus = {}, dragon = {}, all = {} },
    },
    overrides = function(colors) -- add/modify highlights
        return {}
    end,
    theme = "wave",              -- Load "wave" theme when 'background' option is not set
    background = {               -- map the value of 'background' option to a theme
        dark = "wave",
        light = "lotus"
    },
})

-- setup must be called before loading
vim.cmd("colorscheme kanagawa")

-- snacks.nvim: picker replaces telescope for find_files/live_grep/buffers.
-- The telescope preset puts the prompt at the bottom, below the results.
require('snacks').setup({
    picker = {
        enabled = true,
        layout = { preset = "telescope" },
    },
})

-- claudecode.nvim: runs `claude` in a snacks terminal split and exposes the
-- buffer/selection/diagnostics to it via the IDE protocol.
require('claudecode').setup({
    terminal_cmd = "claude",
    terminal = {
        split_side = "right",
        split_width_percentage = 0.35,
        provider = "snacks",
    },
})

local cc_map = function(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { silent = true, desc = desc })
end
cc_map('n', '<leader>ac', '<cmd>ClaudeCode<cr>',            'Toggle Claude')
cc_map('n', '<leader>af', '<cmd>ClaudeCodeFocus<cr>',       'Focus Claude')
cc_map('n', '<leader>ar', '<cmd>ClaudeCode --resume<cr>',   'Resume Claude')
cc_map('n', '<leader>aC', '<cmd>ClaudeCode --continue<cr>', 'Continue Claude')
cc_map('n', '<leader>ab', '<cmd>ClaudeCodeAdd %<cr>',       'Add current buffer')
cc_map('v', '<leader>as', '<cmd>ClaudeCodeSend<cr>',        'Send selection to Claude')
cc_map('n', '<leader>aa', '<cmd>ClaudeCodeDiffAccept<cr>',  'Accept diff')
cc_map('n', '<leader>ad', '<cmd>ClaudeCodeDiffDeny<cr>',    'Deny diff')

-- Ctrl-Space in the Claude terminal: leave terminal mode and jump back to the
-- previous (editor) window. <C-@> is what Ctrl-Space sends under tmux.
vim.api.nvim_create_autocmd('TermOpen', {
    pattern = 'term://*claude*',
    callback = function(ev)
        for _, lhs in ipairs({ '<C-Space>', '<C-@>' }) do
            vim.keymap.set('t', lhs, [[<C-\><C-n><C-w>p]],
                { buffer = ev.buf, silent = true, desc = 'Leave Claude terminal' })
        end
    end,
})
