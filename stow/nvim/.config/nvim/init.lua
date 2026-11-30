-- Neovim: IDE-like setup with native package management (vim.pack, Neovim 0.12+).
-- Plugins: mini.nvim (editing/UI), telescope.nvim + plenary (fuzzy finding via fd/ripgrep).
-- LSP: Neovim's built-in client, enabled for servers that are installed (via mise).

vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Plugins ---------------------------------------------------------------------
-- Installed on first start without prompting; update with :lua vim.pack.update()
vim.pack.add({
  "https://github.com/nvim-mini/mini.nvim",
  "https://github.com/nvim-lua/plenary.nvim",
  "https://github.com/nvim-telescope/telescope.nvim",
}, { confirm = false })

-- Options ---------------------------------------------------------------------
require("mini.basics").setup({
  options = { basic = true, extra_ui = true },
  mappings = { basic = true, windows = true },
  autocommands = { basic = true, relnum_in_visual_mode = true },
})
vim.o.relativenumber = true
vim.o.clipboard = "unnamedplus" -- system clipboard (wl-clipboard on Wayland)
vim.o.scrolloff = 8
vim.o.expandtab = true
vim.o.shiftwidth = 2
vim.o.tabstop = 2
vim.o.updatetime = 250

-- UI --------------------------------------------------------------------------
require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons() -- icons for Telescope
require("mini.statusline").setup()
require("mini.tabline").setup()
require("mini.notify").setup()
require("mini.indentscope").setup()
require("mini.cursorword").setup()
require("mini.trailspace").setup()
require("mini.hipatterns").setup({
  highlighters = {
    fixme = { pattern = "%f[%w]()FIXME()%f[%W]", group = "MiniHipatternsFixme" },
    todo = { pattern = "%f[%w]()TODO()%f[%W]", group = "MiniHipatternsTodo" },
    note = { pattern = "%f[%w]()NOTE()%f[%W]", group = "MiniHipatternsNote" },
    hex_color = require("mini.hipatterns").gen_highlighter.hex_color(),
  },
})

-- Editing ---------------------------------------------------------------------
require("mini.pairs").setup()
require("mini.surround").setup()
require("mini.ai").setup()
require("mini.move").setup()
require("mini.splitjoin").setup()
require("mini.completion").setup()

-- Files, git ------------------------------------------------------------------
require("mini.files").setup({ windows = { preview = true } })
require("mini.diff").setup()
require("mini.git").setup()

-- Telescope -------------------------------------------------------------------
require("telescope").setup({
  defaults = { file_ignore_patterns = { "^%.git/" } },
  pickers = { find_files = { hidden = true } }, -- uses fd when available
})
local tb = require("telescope.builtin")
local map = function(lhs, rhs, desc) vim.keymap.set("n", lhs, rhs, { desc = desc }) end

map("<Leader>ff", tb.find_files, "Files")
map("<Leader>fg", tb.live_grep, "Grep (ripgrep)")
map("<Leader>fw", tb.grep_string, "Word under cursor")
map("<Leader>fb", tb.buffers, "Buffers")
map("<Leader>fr", tb.oldfiles, "Recent files")
map("<Leader>fh", tb.help_tags, "Help")
map("<Leader>fk", tb.keymaps, "Keymaps")
map("<Leader>fd", tb.diagnostics, "Diagnostics")
map("<Leader>f/", tb.current_buffer_fuzzy_find, "In buffer")
map("<Leader>fs", tb.lsp_document_symbols, "Symbols (file)")
map("<Leader>fS", tb.lsp_dynamic_workspace_symbols, "Symbols (workspace)")

map("<Leader>e", function() MiniFiles.open(vim.api.nvim_buf_get_name(0)) end, "File explorer")
map("<Leader>gc", tb.git_commits, "Commits")
map("<Leader>gb", tb.git_branches, "Branches")
map("<Leader>gd", function() MiniDiff.toggle_overlay(0) end, "Diff overlay")
map("<Leader>gs", function() MiniGit.show_at_cursor() end, "Show at cursor")
map("<Leader>lf", function() vim.lsp.buf.format() end, "Format")
map("<Leader>ld", vim.diagnostic.open_float, "Line diagnostics")
map("<Leader>x", function() MiniTrailspace.trim() end, "Trim trailing whitespace")

-- Key hints -------------------------------------------------------------------
local miniclue = require("mini.clue")
miniclue.setup({
  triggers = {
    { mode = "n", keys = "<Leader>" }, { mode = "x", keys = "<Leader>" },
    { mode = "n", keys = "g" }, { mode = "x", keys = "g" },
    { mode = "n", keys = "'" }, { mode = "n", keys = "`" },
    { mode = "n", keys = '"' }, { mode = "x", keys = '"' },
    { mode = "i", keys = "<C-r>" }, { mode = "c", keys = "<C-r>" },
    { mode = "n", keys = "<C-w>" },
    { mode = "n", keys = "z" }, { mode = "x", keys = "z" },
    { mode = "n", keys = "[" }, { mode = "n", keys = "]" },
  },
  clues = {
    { mode = "n", keys = "<Leader>f", desc = "+Find" },
    { mode = "n", keys = "<Leader>g", desc = "+Git" },
    { mode = "n", keys = "<Leader>l", desc = "+LSP" },
    miniclue.gen_clues.builtin_completion(),
    miniclue.gen_clues.g(),
    miniclue.gen_clues.marks(),
    miniclue.gen_clues.registers(),
    miniclue.gen_clues.windows(),
    miniclue.gen_clues.z(),
  },
})

-- LSP -------------------------------------------------------------------------
-- Built-in defaults: K hover, grn rename, gra code action, grr references,
-- gri implementation, gO symbols, [d / ]d diagnostics.
vim.diagnostic.config({ virtual_text = true, severity_sort = true })

local servers = {
  lua_ls = {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    root_markers = { ".luarc.json", ".git" },
    settings = { Lua = { runtime = { version = "LuaJIT" }, workspace = { library = { vim.env.VIMRUNTIME } } } },
  },
  rust_analyzer = {
    cmd = { "rust-analyzer" },
    filetypes = { "rust" },
    root_markers = { "Cargo.toml", ".git" },
  },
  ts_ls = {
    cmd = { "typescript-language-server", "--stdio" },
    filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
    root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
  },
  ruby_lsp = {
    cmd = { "ruby-lsp" },
    filetypes = { "ruby", "eruby" },
    root_markers = { "Gemfile", ".git" },
  },
}
for name, config in pairs(servers) do
  if vim.fn.executable(config.cmd[1]) == 1 then
    vim.lsp.config(name, config)
    vim.lsp.enable(name)
  end
end
