local git_harness = require("tests.util.git_harness")
local neogit = require("neogit")
local notification = require("neogit.lib.notification")

neogit.setup {}

describe("discarding untracked files", function()
  local confirm = vim.fn.confirm
  local warn = notification.warn

  before_each(function()
    git_harness.prepare_repository()
    vim.fn.confirm = function()
      return 1
    end
  end)

  after_each(function()
    vim.fn.confirm = confirm
    notification.warn = warn
    neogit.close()
  end)

  local function discard(pattern, keys)
    vim.cmd("Neogit")
    assert.is_true(vim.wait(5000, function()
      return vim.fn.search(pattern, "cw") > 0
    end))
    local refreshed = false
    vim.api.nvim_create_autocmd("User", {
      pattern = "NeogitStatusRefreshed",
      once = true,
      callback = function()
        refreshed = true
      end,
    })
    vim.api.nvim_feedkeys(keys, "x", false)
    assert.is_true(vim.wait(5000, function()
      return refreshed
    end))
  end

  for _, case in ipairs {
    { target = "directory", pattern = [[\.project/$]], keys = "x" },
    { target = "visual selection", pattern = [[\.project/$]], keys = "Vx" },
    { target = "section", pattern = "^Untracked files", keys = "x" },
  } do
    it("keeps ignored files and their buffers when discarding a " .. case.target, function()
      vim.fn.writefile({ ".env", ".venv/" }, ".gitignore")
      git_harness.exec { "git", "add", ".gitignore" }
      vim.fn.mkdir(".project/.venv", "p")
      vim.fn.writefile({}, ".project/.env")
      vim.fn.writefile({}, ".project/.venv/keep")
      vim.fn.writefile({}, ".project/main.lua")
      local ignored = vim.fn.bufadd(".project/.env")
      local removed = vim.fn.bufadd(".project/main.lua")

      discard(case.pattern, case.keys)

      assert.is_false(vim.api.nvim_buf_is_valid(removed))
      assert.are.equal(0, vim.fn.filereadable(".project/main.lua"))
      assert.are.equal(1, vim.fn.filereadable(".project/.env"))
      assert.are.equal(1, vim.fn.filereadable(".project/.venv/keep"))
      assert.is_true(vim.api.nvim_buf_is_valid(ignored))
      assert.are.equal(case.target == "section" and 0 or 1, vim.fn.filereadable("untracked.txt"))
    end)
  end

  it("removes empty parent directories when Git lists individual files", function()
    git_harness.exec { "git", "config", "status.showUntrackedFiles", "all" }
    vim.fn.mkdir(".dotdir/a", "p")
    vim.fn.writefile({}, ".dotdir/a/b")

    discard([[\.dotdir/a/b$]], "x")

    assert.are.equal(0, vim.fn.isdirectory(".dotdir"))
    assert.are.equal(1, vim.fn.filereadable("untracked.txt"))
  end)

  it("reports a partial discard and keeps the buffer for the remaining file", function()
    vim.fn.mkdir("project/locked", "p")
    vim.fn.writefile({}, "project/locked/file")
    vim.fn.writefile({}, "project/main.lua")
    local buf = vim.fn.bufadd("project/locked/file")
    local removed = vim.fn.bufadd("project/main.lua")
    local warning
    notification.warn = function(message)
      warning = message
    end

    vim.fn.setfperm("project/locked", "r-xr-xr-x")
    if vim.fn.filewritable("project/locked") ~= 0 then
      vim.fn.setfperm("project/locked", "rwxr-xr-x")
      return pending("Requires a user without write access to a read-only directory")
    end

    discard("project/$", "x")

    vim.fn.setfperm("project/locked", "rwxr-xr-x")
    assert.is_truthy(warning and warning:find("project/locked/file", 1, true))
    assert.are.equal(0, vim.fn.filereadable("project/main.lua"))
    assert.is_false(vim.api.nvim_buf_is_valid(removed))
    assert.are.equal(1, vim.fn.filereadable("project/locked/file"))
    assert.is_true(vim.api.nvim_buf_is_valid(buf))
  end)
end)
