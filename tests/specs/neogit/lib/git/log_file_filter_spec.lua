local eq = assert.are.same
local git_log = require("neogit.lib.git.log")
local log_view_ui = require("neogit.buffers.log_view.ui")
local util = require("tests.util.util")

describe("lib.git.log.list file filtering", function()
  local original_cwd

  before_each(function()
    original_cwd = vim.fn.getcwd()
  end)

  after_each(function()
    vim.cmd.cd(vim.fn.fnameescape(original_cwd))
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

  it("returns only commits touching the selected file when graph output is enabled", function()
    local repo_dir = util.create_temp_dir("log-file-filter")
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

    local commits = git_log.list({ "HEAD", "--max-count=256" }, true, { "a.txt" }, true)
    local subjects = vim.tbl_map(
      function(commit)
        return commit.subject
      end,
      vim.tbl_filter(function(commit)
        return commit.oid ~= nil
      end, commits)
    )

    eq({ "merge side", "side a", "master a", "base" }, subjects)
    assert.is_true(vim.tbl_contains(commits, function(commit)
      return commit.oid == nil
    end, { predicate = true }))
    assert.has_no_errors(function()
      log_view_ui.View(commits, {}, { graph = true, decorate = false })
    end)
  end)
end)
