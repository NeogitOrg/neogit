local eq = assert.are.same
local git_harness = require("tests.util.git_harness")
local util = require("tests.util.util")
local git_repo = require("neogit.lib.git.repository")
local CommitViewBuffer = require("neogit.buffers.commit_view")

describe("CommitViewBuffer", function()
  -- https://github.com/NeogitOrg/neogit/issues/1418
  it("opens a commit that updates a submodule when diff.submodule=log is set", function()
    local dir = git_harness.prepare_repository()
    require("neogit").setup {}
    git_repo.instance(dir)

    local sub_dir = util.create_temp_dir("submodule-dir")
    util.system { "git", "-C", sub_dir, "init", "-q" }
    util.system { "git", "-C", sub_dir, "config", "user.email", "test@neogit-test.test" }
    util.system { "git", "-C", sub_dir, "config", "user.name", "Neogit Test" }
    util.system { "git", "-C", sub_dir, "commit", "-q", "--allow-empty", "-m", "one" }

    util.system { "git", "-c", "protocol.file.allow=always", "submodule", "add", "-q", sub_dir, "sub" }
    util.system { "git", "commit", "-q", "-m", "add submodule", "--", ".gitmodules", "sub" }

    util.system { "git", "-C", sub_dir, "commit", "-q", "--allow-empty", "-m", "two" }
    util.system { "git", "-C", "sub", "pull", "-q" }
    util.system { "git", "commit", "-q", "-m", "bump submodule", "--", "sub" }
    util.system { "git", "config", "diff.submodule", "log" }

    local commit_info = CommitViewBuffer.new("HEAD").commit_info

    eq("bump submodule", commit_info.description[1])
    eq("sub", commit_info.diffs[1].file)
    eq(1, #commit_info.diffs[1].hunks)
  end)
end)
