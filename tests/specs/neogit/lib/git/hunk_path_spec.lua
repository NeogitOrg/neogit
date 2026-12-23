local eq = assert.are.same
local git = require("neogit.lib.git")
local util = require("tests.util.util")

-- Neogit caches the repository root for the session, so this can't share a file with specs that use another one.
describe("staging a hunk of a file with a non-ASCII name", function()
  it("applies the patch to that file", function()
    local file = "té.txt"
    vim.api.nvim_set_current_dir(util.create_temp_dir("non-ascii"))
    util.system { "git", "init" }
    vim.fn.writefile({ "one" }, file)
    util.system { "git", "add", "." }
    vim.fn.writefile({ "two" }, file)

    local item = { name = file, mode = "M" }
    git.diff.build("unstaged", item)
    git.index.apply(git.index.generate_patch(item.diff.hunks[1]), { cached = true })

    eq("two\n", util.system { "git", "show", ":" .. file })
  end)
end)
