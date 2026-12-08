local config = require("neogit.config")
local git = require("neogit.lib.git")

describe("DiffBandit integration", function()
  local original_plugin, original_values, original_root, calls

  before_each(function()
    original_plugin = package.loaded.diffbandit
    original_values = config.values
    original_root = git.repo.worktree_root
    config.values = config.get_default_values()
    config.values.diff_viewer = "diffbandit"
    git.repo.worktree_root = "/test repo"
    calls = {}

    local viewer = { get_session = function() end }
    for _, name in ipairs { "git_file", "git_panel", "git_commit", "git_compare" } do
      viewer[name] = function(...)
        calls[#calls + 1] = { name, ... }
        return {}
      end
    end
    package.loaded.diffbandit = viewer
  end)

  after_each(function()
    package.loaded.diffbandit = original_plugin
    config.values = original_values
    git.repo.worktree_root = original_root
  end)

  it("opens the selected path against the index or HEAD according to its section", function()
    local actions = require("neogit.popups.diff.actions")
    local section = "staged"
    local popup = {
      close = function() end,
      get_env = function(_, name)
        return name == "section" and { name = section } or { name = "file with spaces.txt" }
      end,
    }

    actions.this(popup)
    section = "unstaged"
    actions.this(popup)

    assert.are.same({
      { "git_file", "/test repo/file with spaces.txt", { root = "/test repo", mode = "staged" } },
      {
        "git_file",
        "/test repo/file with spaces.txt",
        { root = "/test repo", mode = "unstaged", include_untracked = false },
      },
    }, calls)
  end)

  it("uses the requested comparison for both kinds of range", function()
    local viewer = require("neogit.integrations.diff").get()
    viewer.open("range", "main..topic")
    viewer.open("range", "main...topic")

    assert.are.same({
      { "git_compare", "main", "topic", { root = "/test repo", direct = true } },
      { "git_compare", "main", "topic", { root = "/test repo", direct = false } },
    }, calls)
  end)

  it("keeps the existing conflict viewer when DiffBandit is selected", function()
    config.values.integrations.diffview = false
    config.values.integrations.codediff = true
    assert.are.equal("diffbandit", config.get_diff_viewer())
    assert.are.equal("codediff", config.get_diff_viewer(true))
  end)
end)
