local api = vim.api
local util = require("tests.util.util")
local view = require("neogit.buffers.commit_view")

describe("CommitView navigation in a renamed file", function()
  local original_dir, repo_dir, original_win

  before_each(function()
    original_dir = vim.fn.getcwd()
    original_win = api.nvim_get_current_win()
    repo_dir = util.create_temp_dir("commit-jump")
    api.nvim_set_current_dir(repo_dir)
    util.system { "git", "init", "-b", "main" }
    vim.fn.writefile({ "first", "second", "third" }, "example.txt")
    util.system { "git", "add", "example.txt" }
    util.system { "git", "config", "user.name", "Test" }
    util.system { "git", "config", "user.email", "test@example.com" }
    util.system { "git", "commit", "-m", "add file" }
    require("neogit").setup {}
    local repo = require("neogit.lib.git.repository").instance(repo_dir)
    assert.is_true(repo:dispatch_refresh():wait(5000))
  end)

  after_each(function()
    api.nvim_set_current_win(original_win)
    vim.cmd("only!")
    api.nvim_set_current_dir(original_dir)
    vim.fn.delete(repo_dir, "rf")
  end)

  local function open_rename(original, renamed)
    util.system { "git", "mv", original, renamed }
    vim.fn.writefile({ "first", "changed", "third" }, renamed)
    util.system { "git", "commit", "-am", "rename and edit" }
    view.new("HEAD"):open()
    assert.is_true(vim.fn.search([[\V]] .. original .. " -> " .. renamed, "nw") > 0)
  end

  local function open_line(line, revision, path)
    local oid = vim.trim(util.system { "git", "rev-parse", revision })
    assert.is_true(vim.fn.search("^" .. line .. "$", "w") > 0)
    api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
    assert.are.equal("neogit://" .. oid .. "/" .. path, api.nvim_buf_get_name(0))
    assert.are.equal(line:sub(2), api.nvim_get_current_line())
  end

  it("opens a removed line at the original path in the parent", function()
    open_rename("example.txt", "renamed.txt")
    open_line("-second", "HEAD^", "example.txt")
  end)

  it("opens an added line at the new path in the commit", function()
    open_rename("example.txt", "renamed.txt")
    open_line("+changed", "HEAD", "renamed.txt")
  end)

  it("preserves leading whitespace in the original path", function()
    util.system { "git", "mv", "example.txt", " example.txt" }
    util.system { "git", "commit", "-m", "add leading space" }
    open_rename(" example.txt", "renamed.txt")
    open_line("-second", "HEAD^", " example.txt")
  end)

  it("preserves leading whitespace in the new path", function()
    open_rename("example.txt", " renamed.txt")
    open_line("+changed", "HEAD", " renamed.txt")
  end)

  it("opens the new path in the worktree when pressing a on a removed line", function()
    open_rename("example.txt", "renamed.txt")
    local path = vim.fn.fnamemodify("renamed.txt", ":p")
    assert.is_true(vim.fn.search("^-second$", "w") > 0)
    api.nvim_feedkeys("a", "x", false)
    assert.is_true(vim.wait(1000, function()
      return api.nvim_buf_get_name(0) == path
    end))
    assert.are.equal("", vim.bo.buftype)
  end)
end)
