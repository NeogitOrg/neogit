describe("buffer highlights", function()
  local child

  after_each(function()
    if child then
      vim.fn.jobstop(child)
      child = nil
    end
  end)

  for _, custom_namespace in ipairs { false, true } do
    it(
      "scopes rendered highlights to Neogit buffers" .. (custom_namespace and " with window highlights" or ""),
      function()
        child = vim.fn.jobstart(
          { vim.v.progpath, "--embed", "-u", "NONE", "-i", "NONE", "-n" },
          { rpc = true }
        )
        vim.rpcrequest(child, "nvim_ui_attach", 80, 24, { rgb = true })
        vim.rpcrequest(
          child,
          "nvim_exec_lua",
          [[
        local rtp, custom_namespace = ...
        vim.o.runtimepath = rtp
        local api = vim.api
        local Buffer = require("neogit.lib.buffer")
        local win = api.nvim_get_current_win()
        local ordinary = api.nvim_create_buf(false, true)
        api.nvim_buf_set_lines(ordinary, 0, -1, false, { "fold", "end", "plain" })

        local function neogit(name)
          local buffer = Buffer.create {
            name = name, kind = "replace", bufhidden = "hide", modifiable = true,
          }
          api.nvim_buf_set_lines(buffer.handle, 0, -1, false, { "fold", "end", "plain" })
          return buffer
        end

        api.nvim_set_hl(0, "Normal", { fg = "#eeeeee", bg = "#111111" })
        api.nvim_set_hl(0, "NeogitNormal", { fg = "#cccccc", bg = "#222222" })
        api.nvim_set_hl(0, "Folded", { fg = "#ff0000", bg = "#333333" })
        if custom_namespace then
          local ns = api.nvim_create_namespace("test-window-highlights")
          api.nvim_set_hl(ns, "Folded", { fg = "#00ff00", bg = "#444444" })
          api.nvim_win_set_hl_ns(win, ns)
        end

        local function show(window, buf)
          api.nvim_win_set_buf(window, buf)
          api.nvim_win_call(window, function()
            vim.wo.foldmethod = "manual"
            vim.wo.foldenable = true
            vim.wo.foldtext = ""
            vim.wo.foldminlines = 0
            vim.wo.foldcolumn = "0"
            vim.wo.signcolumn = "no"
            vim.wo.number = false
            vim.wo.relativenumber = false
            vim.wo.foldlevel = 0
            vim.cmd("silent! normal! zE")
            vim.cmd("1,2fold")
          end)
          vim.cmd("redraw!")
        end

        local function attributes(window)
          vim.cmd("redraw!")
          local pos = vim.fn.win_screenpos(window)
          local row, col = pos[1], pos[2]
          assert(vim.fn.screenchar(row, col) == string.byte("f"))
          assert(vim.fn.screenchar(row + 1, col) == string.byte("p"))
          return { vim.fn.screenattr(row, col), vim.fn.screenattr(row + 1, col) }
        end

        local function equal(expected, actual)
          assert(vim.deep_equal(expected, actual), vim.inspect { expected = expected, actual = actual })
        end

        show(win, ordinary)
        local normal = attributes(win)
        assert(normal[1] ~= normal[2])
        local buffer = neogit("NeogitHighlightTest")
        show(win, buffer.handle)
        local git = attributes(win)
        assert(git[1] == git[2] and git[2] ~= normal[2])
        show(win, ordinary)
        equal(normal, attributes(win))
        show(win, buffer.handle)
        equal(git, attributes(win))

        vim.cmd("vsplit")
        local split = api.nvim_get_current_win()
        api.nvim_win_set_hl_ns(split, api.nvim_get_hl_ns { winid = win })
        equal(git, attributes(split))
        equal(git, attributes(win))
        -- Switch a noncurrent window, then reverse redraw order.
        show(win, ordinary)
        equal(normal, attributes(win))
        equal(git, attributes(split))
        show(split, ordinary)
        show(win, buffer.handle)
        equal(normal, attributes(split))
        equal(git, attributes(win))

        -- Multiple Neogit buffers must not reset each other's highlights.
        local second = neogit("NeogitOtherHighlightTest")
        show(split, second.handle)
        equal(git, attributes(split))
        equal(git, attributes(win))
      ]],
          { vim.o.runtimepath, custom_namespace }
        )
      end
    )
  end
end)
