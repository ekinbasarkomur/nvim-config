return {
  -- Mason: LSP/formatter/linter installer UI
  {
    "williamboman/mason.nvim",
    opts = {
      ui = {
        border = "rounded",
        icons = {
          package_installed   = "✓",
          package_pending     = "➜",
          package_uninstalled = "✗",
        },
      },
    },
  },

  -- Mason-lspconfig bridge (LSP servers only)
  {
    "williamboman/mason-lspconfig.nvim",
    dependencies = { "williamboman/mason.nvim" },
    opts = {
      -- rust-analyzer  → rustup component (rustaceanvim manages it)
      -- clangd         → system (Xcode CLT / Apple clangd 21)
      -- ruff           → pip (~/.local/bin)
      -- clang-format   → system
      ensure_installed = { "lua_ls", "pyright", "ts_ls" },
      automatic_installation = true,
    },
  },

  -- Mason non-LSP tools (formatters, DAP adapters)
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    dependencies = { "williamboman/mason.nvim" },
    opts = {
      ensure_installed = {
        "stylua",    -- Lua formatter
        "codelldb",  -- DAP adapter for Rust + C++
      },
      auto_update    = false,
      run_on_start   = true,
    },
  },

  -- Neodev: better Lua/Neovim API completion
  {
    "folke/neodev.nvim",
    opts = {},
  },

  -- LSP config
  {
    "neovim/nvim-lspconfig",
    dependencies = {
      "williamboman/mason.nvim",
      "williamboman/mason-lspconfig.nvim",
      "hrsh7th/cmp-nvim-lsp",
      "folke/neodev.nvim",
    },
    config = function()
      local capabilities = require("cmp_nvim_lsp").default_capabilities()

      vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(args)
          local bufnr = args.buf
          local map = function(keys, func, desc)
            vim.keymap.set("n", keys, func, {
              buffer = bufnr,
              desc = "LSP: " .. desc,
              noremap = true,
              silent = true,
            })
          end

          -- g = go somewhere
          map("gd", vim.lsp.buf.definition,      "Go to definition")
          map("gD", vim.lsp.buf.declaration,     "Go to declaration")
          map("gy", vim.lsp.buf.type_definition, "Go to type definition")
          map("gr", vim.lsp.buf.references,      "References")
          map("gi", vim.lsp.buf.implementation,  "Implementation")
          -- C/C++: K is the cppreference page (plugins/cppman.lua), gK this hover
          if vim.lsp.get_client_by_id(args.data.client_id).name ~= "clangd" then
            map("K",  vim.lsp.buf.hover,           "Hover docs")
          end
          -- <leader>c = change the code
          map("<leader>ca", vim.lsp.buf.code_action,  "Code action")
          map("<leader>cr", vim.lsp.buf.rename,       "Rename symbol")
          -- <leader>x = diagnostics; ]d / [d walk them
          map("[d", vim.diagnostic.goto_prev,    "Prev diagnostic")
          map("]d", vim.diagnostic.goto_next,    "Next diagnostic")
          map("<leader>xl", vim.diagnostic.open_float, "Diagnostic under cursor")
          map("<leader>xx", "<cmd>Telescope diagnostics bufnr=0<cr>", "Diagnostics in this file")
          map("<leader>xX", "<cmd>Telescope diagnostics<cr>", "Diagnostics in the project")

          -- Signature help in insert mode
          vim.keymap.set("i", "<C-s>", vim.lsp.buf.signature_help, {
            buffer = bufnr,
            desc = "LSP: Signature help",
            noremap = true,
            silent = true,
          })
        end,
      })

      local servers = {
        lua_ls = {
          capabilities = capabilities,
          settings = {
            Lua = {
              runtime = { version = "LuaJIT" },
              workspace = {
                checkThirdParty = false,
                library = { vim.env.VIMRUNTIME },
              },
              telemetry = { enable = false },
            },
          },
        },
        pyright = {
          capabilities = capabilities,
        },
        ts_ls = {
          capabilities = capabilities,
        },
        -- C++ — system clangd (Apple clangd 21, installed via Xcode CLT)
        -- Reads compile_commands.json from build/ automatically
        clangd = {
          capabilities = capabilities,
          cmd = { "clangd", "--background-index", "--clang-tidy" },
        },
        -- Rust — rust-analyzer via rustup component
        -- rustaceanvim manages its own server start; skip here if rustaceanvim is active
        rust_analyzer = {
          capabilities = capabilities,
          settings = {
            ["rust-analyzer"] = {
              checkOnSave = {
                command = "clippy",
              },
              cargo = {
                allFeatures = true,
              },
            },
          },
        },
      }

      for server_name, config in pairs(servers) do
        -- rustaceanvim handles rust_analyzer itself; don't double-start it
        if server_name ~= "rust_analyzer" then
          vim.lsp.config(server_name, config)
          vim.lsp.enable(server_name)
        end
      end

      -- Store rust_analyzer config for rustaceanvim to pick up
      vim.g.rust_analyzer_config = servers.rust_analyzer.settings

      vim.diagnostic.config({
        virtual_text = { prefix = "●" },
        signs = true,
        underline = true,
        update_in_insert = false,
        severity_sort = true,
        float = { border = "rounded", source = "always" },
      })
    end,
  },

  -- Completion engine
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
    },
    config = function()
      local cmp = require("cmp")

      cmp.setup({
        window = {
          completion    = cmp.config.window.bordered(),
          documentation = cmp.config.window.bordered(),
        },
        mapping = cmp.mapping.preset.insert({
          ["<C-k>"]     = cmp.mapping.select_prev_item(),
          ["<C-j>"]     = cmp.mapping.select_next_item(),
          ["<C-b>"]     = cmp.mapping.scroll_docs(-4),
          ["<C-f>"]     = cmp.mapping.scroll_docs(4),
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<C-e>"]     = cmp.mapping.abort(),
          ["<CR>"]      = cmp.mapping.confirm({ select = false }),
          -- Tab only walks the menu; with no snippets there is nothing to jump to.
          ["<Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_next_item()
            else
              fallback()
            end
          end, { "i", "s" }),
          ["<S-Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_prev_item()
            else
              fallback()
            end
          end, { "i", "s" }),
        }),
        sources = cmp.config.sources({
          { name = "nvim_lsp" },
          { name = "buffer" },
          { name = "path" },
        }),
      })
    end,
  },
}
