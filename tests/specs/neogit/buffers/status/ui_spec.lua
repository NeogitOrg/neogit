local eq = assert.are.same
local config = require("neogit.config")
local git_harness = require("tests.util.git_harness")
local neogit = require("neogit")
local util = require("tests.util.util")

neogit.setup {}

describe("status file rows", function()
  after_each(function()
    neogit.close()
  end)

  for _, case in ipairs {
    { name = "Unicode labels", mode = "󰎝" },
    { name = "Unicode labels with a tab", mode = "󰎝mod\t", tabstop = 1 },
  } do
    it("aligns filenames after " .. case.name, function()
      git_harness.prepare_repository()
      vim.fn.writefile({ "new file content" }, "added.txt")
      util.system { "git", "add", "--", "added.txt" }

      local edit_win
      if case.tabstop then
        vim.cmd("edit a.txt")
        edit_win = vim.api.nvim_get_current_win()
      end
      vim.o.tabstop = 8
      config.setup { status = { mode_padding = 1, mode_text = { M = case.mode } } }
      vim.cmd(edit_win and "Neogit kind=split" or "Neogit")

      local lines
      assert.is_true(vim.wait(5000, function()
        lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
        return vim.tbl_contains(lines, "Staged changes (2)")
      end))

      if edit_win then
        local status_win = vim.api.nvim_get_current_win()
        vim.bo.tabstop = case.tabstop

        local refreshed = false
        vim.api.nvim_create_autocmd("User", {
          pattern = "NeogitStatusRefreshed",
          once = true,
          callback = function()
            refreshed = true
          end,
        })

        vim.api.nvim_set_current_win(edit_win)
        vim.api.nvim_buf_set_lines(0, -1, -1, false, { "another line" })
        vim.cmd("write")
        assert.is_true(vim.wait(5000, function()
          return refreshed
        end))

        vim.api.nvim_set_current_win(status_win)
        lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
      end

      local unstaged = vim.fn.index(lines, "Unstaged changes (1)") + 1
      local staged = vim.fn.index(lines, "Staged changes (2)") + 1
      local columns = {}
      for _, file in ipairs {
        { unstaged + 1, "a.txt" },
        { staged + 1, "added.txt" },
        { staged + 2, "b.txt" },
      } do
        local lnum, name = unpack(file)
        assert.is_true(vim.endswith(lines[lnum], name))
        local col = #lines[lnum] - #name + 1
        columns[#columns + 1] = vim.fn.virtcol { lnum, col }
      end
      eq({ 10, 10, 10 }, columns)
    end)
  end
end)
