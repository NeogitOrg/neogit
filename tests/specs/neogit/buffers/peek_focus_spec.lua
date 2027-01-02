local util = require("tests.util.util")
local git = require("neogit.lib.git")
local CommitView = require("neogit.buffers.commit_view")

describe("commit preview", function()
  local cwd, repo, view

  before_each(function()
    cwd = vim.fn.getcwd()
    repo = util.create_temp_dir("commit-preview")
    vim.api.nvim_set_current_dir(repo)
    util.system { "git", "init", "-b", "main" }
    util.system { "git", "config", "user.name", "Neogit Test" }
    util.system { "git", "config", "user.email", "test@example.com" }
    for _, message in ipairs { "first", "second", "third" } do
      util.system { "git", "commit", "--allow-empty", "-m", message }
    end
    require("neogit").setup {
      remember_settings = false,
      commit_view = { kind = "vsplit", verify_commit = false },
    }
  end)

  after_each(function()
    if CommitView.is_open() then
      CommitView.instance:close()
    end
    if view then
      view:close()
      view = nil
    end
    vim.api.nvim_set_current_dir(cwd)
    vim.fn.delete(repo, "rf")
  end)

  local function refresh()
    local instance = require("neogit.lib.git.repository").instance(repo)
    assert.is_true(instance:dispatch_refresh():wait(5000))
    return instance.state
  end

  local function peek(key, expected_line)
    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_feedkeys(vim.keycode(key), "x", false)
    assert.are.equal(win, vim.api.nvim_get_current_win())
    assert.are.equal(expected_line, vim.fn.line("."))
    -- Stash rows use stash@{n} rather than a full commit ID.
    local ref = view.buffer.ui:get_commit_under_cursor()
    assert.are.equal(git.rev_parse.oid(ref), CommitView.current_oid())
  end

  local function check_focus(first)
    it("keeps focus when opening the preview with Ctrl-j", function()
      vim.api.nvim_feedkeys(first .. "G", "nx", false)
      peek("<C-j>", first + 1)
      peek("<C-j>", first + 2)
      peek("<C-k>", first + 1)
    end)

    it("keeps focus when opening the preview with Ctrl-k", function()
      vim.api.nvim_feedkeys((first + 2) .. "G", "nx", false)
      peek("<C-k>", first + 1)
      peek("<C-k>", first)
      peek("<C-j>", first + 1)
    end)

    it("moves focus to the commit on Enter", function()
      vim.api.nvim_feedkeys(first .. "G", "nx", false)
      vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
      assert.are.equal("NeogitCommitView", vim.bo.filetype)
    end)
  end

  describe("in ReflogView", function()
    before_each(function()
      refresh()
      view = require("neogit.buffers.reflog_view").new(git.reflog.list("HEAD", {}), "Reflog")
      view:open()
    end)

    check_focus(1)
  end)

  describe("in RefsView", function()
    before_each(function()
      util.system { "git", "branch", "first", "HEAD~2" }
      util.system { "git", "branch", "second", "HEAD~1" }
      refresh()
      view = require("neogit.buffers.refs_view").new(git.refs.list_parsed(), repo)
      view:open()
    end)

    check_focus(2) -- Skip the Branches heading.
  end)

  describe("in StashListView", function()
    before_each(function()
      for i = 1, 3 do
        vim.fn.writefile({ tostring(i) }, "file")
        util.system { "git", "stash", "push", "--include-untracked" }
      end
      local state = refresh()
      view = require("neogit.buffers.stash_list_view").new(state.stashes.items)
      view:open()
    end)

    check_focus(1)
  end)
end)
