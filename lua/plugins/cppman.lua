-- C++ docs on K: the cppreference.com page for the symbol under the cursor, with its
-- synopsis, every overload explained and the example program, through cppman.
--
-- clangd's hover only shows the signature, so it is asked first for the qualified name
-- ("insert" under the cursor becomes std::vector::insert), then cppman renders the page
-- in a split on the right. gK keeps clangd's own hover. Symbols that are not from the
-- standard library (your own classes) fall back to the hover.
--
-- Needs `cppman` (pip) and `groff` (brew). The first visit of a page downloads it into
-- ~/.cache/cppman; `cppman -c` caches every page for offline use.
return {
  {
    name = "cppman",
    dir = vim.fn.stdpath("config"),
    virtual = true,
    lazy = false, -- the FileType autocmd below must exist before the first C++ buffer opens
    config = function()
      -- The cppman page name from clangd's hover markdown, or nil when the symbol is not
      -- from the standard library. clangd writes, for example:
      --   ### instance-method `insert`        + "// In vector<int>"      -> std::vector::insert
      --   ### class `vector<int, ...>`        + "// In namespace std"    -> std::vector
      --   ### function `sort`                 + "// In namespace std"    -> std::sort
      -- and "provided by `<vector>`" only for symbols that come from a library header.
      local function page_name(markdown)
        if not markdown:match("provided by `<") then
          return nil
        end
        local name = markdown:match("^###%s+[%w%-]+%s+`([^`]+)`")
        local scope = markdown:match("// In ([^\n]+)")
        if not name or not scope then
          return nil
        end
        name = name:gsub("<.*$", ""):gsub("%(.*$", "")
        scope = scope:gsub("<.*$", ""):gsub("^namespace%s+", "")
        if scope == "" then
          return nil
        end
        if not scope:match("^std") then
          scope = "std::" .. scope
        end
        return scope .. "::" .. name
      end

      local function show(page, lines)
        local buf = vim.fn.bufnr("cppman://" .. page)
        if buf == -1 then
          buf = vim.api.nvim_create_buf(false, true)
          vim.api.nvim_buf_set_name(buf, "cppman://" .. page)
        end
        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.bo[buf].modifiable = false
        vim.bo[buf].buftype = "nofile"
        vim.bo[buf].bufhidden = "hide"
        vim.bo[buf].filetype = "man"
        vim.b[buf].cppman = true
        vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf, silent = true, desc = "close docs" })

        local win
        for _, w in ipairs(vim.api.nvim_list_wins()) do
          if vim.b[vim.api.nvim_win_get_buf(w)].cppman then
            win = w
          end
        end
        if win then
          vim.api.nvim_win_set_buf(win, buf)
        else
          vim.cmd("vertical botright 84new")
          win = vim.api.nvim_get_current_win()
          vim.api.nvim_win_set_buf(win, buf)
        end
        vim.api.nvim_set_current_win(win)
        vim.wo[win].wrap = false
        vim.wo[win].number = false
        vim.wo[win].relativenumber = false
        vim.api.nvim_win_set_cursor(win, { 1, 0 })
      end

      local function open(page)
        vim.notify("cppman: " .. page, vim.log.levels.INFO)
        vim.system(
          { "sh", "-c", "cppman --force-columns 80 " .. vim.fn.shellescape(page) .. " | col -b" },
          { text = true },
          function(result)
            vim.schedule(function()
              local lines = vim.split(result.stdout or "", "\n")
              if result.code ~= 0 or #lines < 5 then
                vim.notify("cppman: no page for " .. page .. "\n" .. (result.stderr or ""), vim.log.levels.WARN)
                vim.lsp.buf.hover()
                return
              end
              show(page, lines)
            end)
          end
        )
      end

      local function docs()
        local params = vim.lsp.util.make_position_params(0, "utf-8")
        vim.lsp.buf_request(0, "textDocument/hover", params, function(_, result)
          local markdown = result and result.contents and result.contents.value
          local page = markdown and page_name(markdown)
          if page then
            open(page)
          else
            vim.lsp.buf.hover()
          end
        end)
      end

      vim.api.nvim_create_autocmd("FileType", {
        pattern = { "cpp", "c" },
        callback = function(ev)
          vim.keymap.set("n", "K", docs, { buffer = ev.buf, silent = true, desc = "cppreference docs" })
          vim.keymap.set("n", "gK", vim.lsp.buf.hover, { buffer = ev.buf, silent = true, desc = "LSP: Hover docs" })
        end,
      })
      -- :Cppman std::vector::insert, for a page that is not under the cursor.
      vim.api.nvim_create_user_command("Cppman", function(cmd) open(cmd.args) end, { nargs = 1 })
    end,
  },
}
