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
end)
