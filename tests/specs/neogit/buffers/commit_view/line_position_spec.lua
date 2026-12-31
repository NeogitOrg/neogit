local api = vim.api
local util = require("tests.util.util")
local view = require("neogit.buffers.commit_view")

describe("CommitView line positions", function()
  local lines
  local original_dir, repo_dir, original_win

  before_each(function()
    original_dir = vim.fn.getcwd()
    original_win = api.nvim_get_current_win()
    repo_dir = util.create_temp_dir("commit-jump")
    api.nvim_set_current_dir(repo_dir)
    util.system { "git", "init", "-b", "main" }
    lines = {}
    for i = 1, 25 do
      lines[i] = "line " .. i
    end
    vim.fn.writefile(lines, "example.txt")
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

  local function check_jump(line, revision, row)
    local oid = vim.trim(util.system { "git", "rev-parse", revision })
    view.new("HEAD"):open()
    assert.is_true(vim.fn.search("^" .. line .. "$", "w") > 0)
    api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
    assert.are.equal("neogit://" .. oid .. "/example.txt", api.nvim_buf_get_name(0))
    assert.are.equal(row, api.nvim_win_get_cursor(0)[1])
    assert.are.equal(line:sub(2), api.nvim_get_current_line())
  end

  it("opens the selected line of an added file", function()
    check_jump("+line 2", "HEAD", 2)
  end)

  it("opens the selected line of a deleted file", function()
    util.system { "git", "rm", "example.txt" }
    util.system { "git", "commit", "-m", "delete file" }
    check_jump("-line 2", "HEAD^", 2)
  end)

  describe("when an earlier hunk shifts the line numbers", function()
    before_each(function()
      lines[18] = "changed"
      table.insert(lines, 1, "second prefix")
      table.insert(lines, 1, "first prefix")
      vim.fn.writefile(lines, "example.txt")
      util.system { "git", "commit", "-am", "insert two lines and edit a later line" }
    end)

    it("opens a removed line in the parent", function()
      check_jump("-line 18", "HEAD^", 18)
    end)

    it("opens an added line in the commit", function()
      check_jump("+changed", "HEAD", 20)
    end)

    it("opens a context line in the commit", function()
      check_jump(" line 19", "HEAD", 21)
    end)
  end)
end)
