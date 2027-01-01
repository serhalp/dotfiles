---@type LazySpec
return {
  -- use mason-tool-installer to configure LSP, DAP, and Formatter/Linter installations
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    -- overrides `require("mason-tool-installer").setup(...)`
    opts = {
      ensure_installed = {
        "angular-language-server",
        "astro-language-server",
        "bash-language-server",
        -- TODO(serhalp) Conditionally enable commitlint
        -- "commitlint",
        "css-lsp",
        -- FIXME(serhalp) Configure conditional loading for Deno files
        -- "deno",
        "eslint-lsp",
        "gh-actions-language-server",
        "oxfmt",
        "oxlint",
        "html-lsp",
        "json-lsp",
        "lua-language-server",
        "marksman",
        "mdx-analyzer",
        "mmdc",
        "prettier",
        "python-lsp-server",
        -- TODO(serhalp) Use this instead of `marksman`?
        -- "remark-language-server",
        -- Installed with gem, so it fails on every start without Ruby.
        { "ruby-lsp", condition = function() return vim.fn.executable "gem" == 1 end },
        "shellcheck",
        "stylua",
        "svelte-language-server",
        "tailwindcss-language-server",
        "typescript-language-server",
        "unocss-language-server",
        "vim-language-server",
        "vue-language-server",
        "yaml-language-server",
      },
    },
  },
}
