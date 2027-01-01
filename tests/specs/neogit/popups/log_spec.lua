local fuzzy_finder = require("neogit.buffers.fuzzy_finder")
local util = require("tests.util.util")

describe("log popup", function()
  local original_cwd
  local original_open_async

  local function close_neogit_buffers()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype:match("^Neogit") then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
  end

  before_each(function()
    original_cwd = vim.fn.getcwd()
    original_open_async = fuzzy_finder.open_async
  end)

  after_each(function()
    fuzzy_finder.open_async = original_open_async
    close_neogit_buffers()
    vim.cmd.cd(vim.fn.fnameescape(original_cwd))

    local state = require("neogit.lib.state")
    if state.loaded then
      state._reset()
    end
  end)

  local function commit_file(filename, content, message)
    vim.fn.writefile({ content }, filename)
    util.system { "git", "add", filename }
    util.system {
      "git",
      "-c",
      "user.name=Neogit Test",
      "-c",
      "user.email=test@neogit-test.test",
      "commit",
      "-m",
      message,
    }
  end

  local function prepare_branched_repo()
    local repo_dir = util.create_temp_dir("log-popup-file-filter")
    vim.cmd.cd(vim.fn.fnameescape(repo_dir))
    util.system { "git", "init", "--initial-branch", "master" }

    commit_file("a.txt", "base", "base")
    commit_file("a.txt", "master", "master a")
    util.system { "git", "checkout", "-b", "side", "HEAD~1" }
    commit_file("a.txt", "side", "side a")
    util.system { "git", "checkout", "master" }
    util.system({
      "git",
      "-c",
      "user.name=Neogit Test",
      "-c",
      "user.email=test@neogit-test.test",
      "merge",
      "--no-ff",
      "--no-commit",
      "-X",
      "ours",
      "side",
    }, true, "failed to prepare merge")
    commit_file("a.txt", "merged", "merge side")
    commit_file("b.txt", "b", "b only")

    return repo_dir
  end

  it("shows only commits touching files selected with limit to files", function()
    prepare_branched_repo()

    require("neogit").setup { remember_settings = false }
    require("neogit.popups.log").create()

    local popup = require("neogit.lib.popup").instance
    assert.is_not_nil(popup)

    fuzzy_finder.open_async = function()
      return { "a.txt" }
    end

    local option
    for _, arg in ipairs(popup.state.args) do
      if arg.description == "Limit to files" then
        option = arg
        break
      end
    end
    assert.is_not_nil(option)

    local async = require("neogit.lib.async")
    local option_set = false
    async.void(function()
      popup:set_option(option)
      option_set = true
    end)()

    assert.is_true(vim.wait(2000, function()
      return option_set
    end, 20))
    assert.are.same({ "a.txt" }, popup.state.env.files)

    vim.api.nvim_feedkeys("l", "x", false)
    assert.is_true(vim.wait(3000, function()
      return vim.bo.filetype == "NeogitLogView"
    end, 20))

    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    local buffer_text = table.concat(lines, "\n")

    assert.is_true(buffer_text:find("merge side", 1, true) ~= nil)
    assert.is_true(buffer_text:find("side a", 1, true) ~= nil)
    assert.is_true(buffer_text:find("master a", 1, true) ~= nil)
    assert.is_true(buffer_text:find("base", 1, true) ~= nil)
    assert.is_nil(buffer_text:find("b only", 1, true))
  end)

  it("cycles from the default order through all three explicit orders and back", function()
    require("neogit").setup { remember_settings = false }
    local popup = require("neogit.popups.log").create()
    local function assert_order(label, expected_args)
      local args = vim.tbl_filter(function(arg)
        return arg:match("%-order$")
      end, popup:get_arguments())
      assert.are.same(expected_args, args)

      local row = vim.fn.search("^-o ", "nw") - 1
      assert.is_true(row >= 0)
      local line = vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1]
      local enabled = {}
      local marks = vim.api.nvim_buf_get_extmarks(0, -1, { row, 0 }, { row, -1 }, { details = true })
      for _, mark in ipairs(marks) do
        local hl = mark[4]
        if hl.hl_group == "NeogitPopupConfigEnabled" then
          local text = line:sub(mark[3] + 1, hl.end_col)
          -- The shared prefix and suffix are highlighted too.
          if text:match("^%a") then
            table.insert(enabled, text)
          end
        end
      end
      assert.are.same({ label }, enabled)
    end

    assert_order(nil, {})
    for _, value in ipairs { "topo", "author-date", "date" } do
      vim.api.nvim_feedkeys("-o", "x", false)
      assert_order(value, { "--" .. value .. "-order" })
    end
    vim.api.nvim_feedkeys("-o", "x", false)
    assert_order(nil, {})
  end)
end)
