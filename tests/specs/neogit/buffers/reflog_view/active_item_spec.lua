local util = require("tests.util.util")
local git = require("neogit.lib.git")
local ReflogView = require("neogit.buffers.reflog_view")
local CommitView = require("neogit.buffers.commit_view")

describe("reflog preview", function()
  local cwd, repo, view

  before_each(function()
    cwd = vim.fn.getcwd()
    repo = util.create_temp_dir("reflog-preview")
    vim.api.nvim_set_current_dir(repo)
    util.system { "git", "init", "-b", "main" }
    util.system { "git", "config", "user.name", "Neogit Test" }
    util.system { "git", "config", "user.email", "test@example.com" }
    for _, message in ipairs { "first", "second" } do
      vim.fn.writefile({ message }, "file")
      util.system { "git", "add", "file" }
      util.system { "git", "commit", "-m", message }
    end
    -- Both checkouts point to commits that occur again further down the reflog.
    util.system { "git", "checkout", "-b", "side", "HEAD~" }
    util.system { "git", "checkout", "main" }
    require("neogit").setup {
      remember_settings = false,
      commit_view = { kind = "vsplit", verify_commit = false },
    }
    local instance = require("neogit.lib.git.repository").instance(repo)
    assert.is_true(instance:dispatch_refresh():wait(5000))
    view = ReflogView.new(git.reflog.list("HEAD", {}), "Reflog")
    view:open()
  end)

  after_each(function()
    if CommitView.is_open() then
      CommitView.instance:close()
    end
    if view then
      view:close()
    end
    vim.api.nvim_set_current_dir(cwd)
    vim.fn.delete(repo, "rf")
  end)

  local function assert_highlights(expected)
    vim.cmd("redraw!")
    local ns = view.buffer:get_namespace_id("ActiveItem")
    local marks = vim.api.nvim_buf_get_extmarks(view.buffer.handle, ns, 0, -1, {})
    local lines = vim.tbl_map(function(mark)
      return mark[2] + 1
    end, marks)
    assert.are.same(expected, lines)
  end

  it("highlights every occurrence of the displayed commit", function()
    assert.are.equal(view.entries[1].oid, view.entries[3].oid)
    assert.are.equal(view.entries[2].oid, view.entries[4].oid)
    assert_highlights {}
    vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
    assert_highlights { 1, 3 }

    view.buffer:focus()
    vim.api.nvim_feedkeys(vim.keycode("<C-j>"), "x", false)
    assert_highlights { 2, 4 }
    vim.cmd("normal! j")
    assert_highlights { 2, 4 }
    vim.cmd("normal! j")
    vim.api.nvim_feedkeys(vim.keycode("<C-k>"), "x", false)
    assert_highlights { 1, 3 }

    CommitView.instance:close()
    assert_highlights {}
  end)
end)
