local eq = assert.are.same
local git = require("neogit.lib.git")

describe("lib.git.diff", function()
  describe("#parse", function()
    it("finds the file of a diff that also changes the file mode", function()
      local diff = git.diff.parse({
        "diff --git a/run.sh b/run.sh",
        "old mode 100644",
        "new mode 100755",
        "index 07193989308c..f97e4e81b1b8",
        "--- a/run.sh",
        "+++ b/run.sh",
        "@@ -1 +1 @@",
        "-one",
        "+two",
      }, {})

      eq("modified", diff.kind)
      eq("run.sh", diff.file)
      eq("run.sh", diff.hunks[1].file)
    end)

    it("uses the new path for the hunks of a renamed file", function()
      local diff = git.diff.parse({
        "diff --git a/old.txt b/new.txt",
        "similarity index 90%",
        "rename from old.txt",
        "rename to new.txt",
        "index 07193989308c..f97e4e81b1b8 100644",
        "--- a/old.txt",
        "+++ b/new.txt",
        "@@ -1 +1 @@",
        "-one",
        "+two",
      }, {})

      eq("renamed", diff.kind)
      eq("old.txt -> new.txt", diff.file)
      eq("new.txt", diff.hunks[1].file)
      eq("old.txt", diff.hunks[1].original_file)
    end)

    it("handles a rename that also changes the file mode", function()
      local diff = git.diff.parse({
        "diff --git a/old.sh b/new.sh",
        "old mode 100644",
        "new mode 100755",
        "similarity index 90%",
        "rename from old.sh",
        "rename to new.sh",
        "index 07193989308c..f97e4e81b1b8",
        "--- a/old.sh",
        "+++ b/new.sh",
        "@@ -1 +1 @@",
        "-one",
        "+two",
      }, {})

      eq("renamed", diff.kind)
      eq("old.sh -> new.sh", diff.file)
      eq({ "rename from old.sh", "rename to new.sh" }, diff.info)
      eq("new.sh", diff.hunks[1].file)
      eq("old.sh", diff.hunks[1].original_file)
    end)
  end)
end)
