local neogit = require("neogit")
local CommitView = require("neogit.buffers.commit_view")
local util = require("tests.util.util")

describe("status active commit", function()
  local cwd, repo

  before_each(function()
    cwd = vim.fn.getcwd()
    repo = util.create_temp_dir("status-active-commit")
    vim.api.nvim_set_current_dir(repo)
    util.system { "git", "init", "-b", "main" }
    util.system { "git", "config", "user.name", "Neogit Test" }
    util.system { "git", "config", "user.email", "test@example.com" }
    util.system { "git", "commit", "--allow-empty", "-m", "base" }

    -- The upstream and push remote both point one commit behind main.
    for _, remote in ipairs { "origin", "fork" } do
      util.system { "git", "remote", "add", remote, "." }
      util.system { "git", "update-ref", "refs/remotes/" .. remote .. "/main", "HEAD" }
    end
    util.system { "git", "branch", "--set-upstream-to=origin/main" }
    util.system { "git", "config", "branch.main.pushRemote", "fork" }
    util.system { "git", "commit", "--allow-empty", "-m", "local commit" }

    neogit.setup {
      remember_settings = false,
      commit_view = { kind = "vsplit", verify_commit = false },
      sections = { unmerged_upstream = { folded = false }, unmerged_pushRemote = { folded = false } },
    }
    neogit.open()
  end)

  after_each(function()
    if CommitView.is_open() then
      CommitView.instance:close()
    end
    neogit.close()
    vim.api.nvim_set_current_dir(cwd)
    vim.fn.delete(repo, "rf")
  end)

  it("highlights the same commit under both Unmerged into and Unpushed to", function()
    local unmerged, unpushed
    assert.is_true(vim.wait(5000, function()
      unmerged = vim.fn.search("^Unmerged into origin/main", "nw")
      unpushed = vim.fn.search("^Unpushed to fork/main", "nw")
      return unmerged > 0 and unpushed > 0
    end))
    assert.matches("local commit", vim.fn.getline(unmerged + 1), 1, true)
    assert.matches("local commit", vim.fn.getline(unpushed + 1), 1, true)

    local buffer = neogit.status.instance().buffer
    vim.api.nvim_win_set_cursor(0, { unmerged + 1, 0 })
    vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
    vim.cmd("redraw!")

    local ns = buffer:get_namespace_id("ActiveItem")
    local marks = vim.api.nvim_buf_get_extmarks(buffer.handle, ns, 0, -1, {})
    local lines = vim.tbl_map(function(mark)
      return mark[2] + 1
    end, marks)
    assert.are.same({ unmerged + 1, unpushed + 1 }, lines)
  end)
end)
