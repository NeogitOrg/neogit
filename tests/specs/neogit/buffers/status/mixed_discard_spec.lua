local api = vim.api
local input = require("neogit.lib.input")
local notification = require("neogit.lib.notification")
local util = require("tests.util.util")

local function git(...)
  return vim.trim(util.system { "git", ... })
end

describe("visual discard across status sections", function()
  local original_dir, repo_dir, original_win, get_permission, warn
  local prompt, warning

  before_each(function()
    original_dir = vim.fn.getcwd()
    original_win = api.nvim_get_current_win()
    repo_dir = util.create_temp_dir("mixed-discard")
    api.nvim_set_current_dir(repo_dir)
    git("init", "-b", "main")
    git("config", "user.name", "Neogit Test")
    git("config", "user.email", "test@example.com")
    vim.fn.writefile({ "base" }, "tracked")
    git("add", "tracked")
    git("commit", "-m", "initial")
    vim.fn.writefile({ "saved" }, "tracked")
    git("stash", "push", "-m", "saved")
    vim.fn.writefile({ "unsaved" }, "untracked.txt")
    vim.fn.writefile({ "another" }, "another.txt")

    get_permission, warn = input.get_permission, notification.warn
    prompt, warning = nil, nil
    input.get_permission = function(message)
      prompt = message
      return true
    end
    notification.warn = function(message)
      warning = message
    end

    local neogit = require("neogit")
    neogit.setup { remember_settings = false, sections = { stashes = { folded = false } } }
    neogit.open()
    assert.is_true(vim.wait(3000, function()
      return vim.fn.search("stash@{0}", "nw") > 0
    end))
  end)

  after_each(function()
    input.get_permission, notification.warn = get_permission, warn
    require("neogit").close()
    api.nvim_set_current_win(original_win)
    api.nvim_set_current_dir(original_dir)
    vim.fn.delete(repo_dir, "rf")
  end)

  it("asks about both selected files in one section and respects cancellation", function()
    input.get_permission = function(message)
      prompt = message
      return false
    end
    assert.is_true(vim.fn.search("another.txt", "w") > 0)
    api.nvim_feedkeys("V", "x", false)
    assert.is_true(vim.fn.search("untracked.txt", "W") > 0)
    api.nvim_feedkeys("x", "x", false)

    assert.is_true(vim.wait(1000, function()
      return prompt ~= nil or warning ~= nil
    end))
    assert.matches("2 files", prompt)
    assert.is_nil(warning)
    assert.are.same({ "another" }, vim.fn.readfile("another.txt"))
    assert.are.same({ "unsaved" }, vim.fn.readfile("untracked.txt"))
  end)

  it("protects the file and stash without offering a misleading confirmation", function()
    local stash = git("rev-parse", "refs/stash")
    assert.is_true(vim.fn.search("untracked.txt", "w") > 0)
    api.nvim_feedkeys("V", "x", false)
    assert.is_true(vim.fn.search("stash@{0}", "W") > 0)
    api.nvim_feedkeys("x", "x", false)

    assert.is_true(vim.wait(1000, function()
      return prompt ~= nil or warning ~= nil
    end))
    assert.is_nil(prompt)
    assert.matches("section", warning)
    assert.are.same({ "unsaved" }, vim.fn.readfile("untracked.txt"))
    assert.are.equal(stash, git("rev-parse", "refs/stash"))
  end)
end)
