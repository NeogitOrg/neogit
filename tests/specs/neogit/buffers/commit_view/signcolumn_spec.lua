local api = vim.api
local util = require("tests.util.util")
local neogit = require("neogit")

describe("CommitView sign column", function()
  local cwd, repo, signcolumn

  before_each(function()
    cwd = vim.fn.getcwd()
    signcolumn = vim.o.signcolumn
    vim.o.signcolumn = "yes:1"
    repo = util.create_temp_dir("commit-signcolumn")
    api.nvim_set_current_dir(repo)
    util.system { "git", "init", "-b", "main" }
    util.system { "git", "config", "user.name", "Test" }
    util.system { "git", "config", "user.email", "test@example.com" }
    util.system { "git", "commit", "--allow-empty", "-m", "first item" }
    util.system { "git", "commit", "--allow-empty", "-m", "second item" }
  end)

  local function open_status(kind)
    neogit.setup {
      remember_settings = false,
      commit_view = { kind = kind },
      sections = { recent = { folded = false } },
    }
    neogit.open()
    assert.is_true(vim.wait(3000, function()
      return vim.fn.search("first item", "nw") > 0
    end))
  end

  after_each(function()
    neogit.close()
    vim.o.signcolumn = signcolumn
    api.nvim_set_current_dir(cwd)
    vim.fn.delete(repo, "rf")
  end)

  local function open_commit(status, subject, revision)
    api.nvim_set_current_win(status)
    assert.is_true(vim.fn.search("Recent Commits", "w") > 0)
    assert.is_true(vim.fn.search(subject, "W") > 0)
    api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
    assert.are.equal("NeogitCommitView", vim.bo.filetype)
    local expected = vim.trim(util.system { "git", "rev-parse", revision })
    assert.are.equal(expected, require("neogit.buffers.commit_view").current_oid())
    assert.are.equal("yes:1", vim.wo.signcolumn)
    return api.nvim_get_current_win()
  end

  for _, kind in ipairs { "split", "vsplit" } do
    it("keeps the sign column when reusing a " .. kind .. " from Recent Commits", function()
      open_status(kind)
      local status = api.nvim_get_current_win()
      local win = open_commit(status, "second item", "HEAD")
      assert.are.equal(win, open_commit(status, "first item", "HEAD^"))
    end)
  end
end)
