local util = require("tests.util.util")

local function wait_for(predicate, timeout)
  return vim.wait(timeout or 2000, predicate, 20)
end

describe("status buffer actions", function()
  local original_cwd
  local original_confirm

  before_each(function()
    original_cwd = vim.fn.getcwd()
    original_confirm = vim.fn.confirm
  end)

  after_each(function()
    vim.fn.confirm = original_confirm
    local instance = require("neogit.buffers.status").instance()
    if instance then
      instance:close()
    end
    vim.api.nvim_set_current_dir(original_cwd)
  end)

  it("discards multiple visually selected unstaged files below the repository root", function()
    local root = util.create_temp_dir("status-actions")
    vim.api.nvim_set_current_dir(root)

    util.system { "git", "init", "-b", "master" }
    util.system { "git", "config", "user.email", "test@neogit-test.test" }
    util.system { "git", "config", "user.name", "Neogit Test" }
    util.system { "mkdir", "-p", "subdir" }
    vim.fn.writefile({ "one" }, root .. "/subdir/one.txt")
    vim.fn.writefile({ "two" }, root .. "/subdir/two.txt")
    util.system { "git", "add", "." }
    util.system { "git", "commit", "-m", "initial commit" }
    vim.fn.writefile({ "one changed" }, root .. "/subdir/one.txt")
    vim.fn.writefile({ "two changed" }, root .. "/subdir/two.txt")

    vim.api.nvim_set_current_dir(root .. "/subdir")
    require("neogit").setup {}
    require("neogit").open { cwd = vim.fn.getcwd(), kind = "split" }

    local status = require("neogit.buffers.status")
    local instance
    local first_file_line
    assert(
      wait_for(function()
        instance = status.instance(vim.fn.getcwd())
        if not instance or not instance.buffer then
          return false
        end

        for index, line in ipairs(instance.buffer:get_lines(0, -1, false)) do
          if line:match("modified%s+subdir/one%.txt") then
            first_file_line = index
            return true
          end
        end

        return false
      end),
      "status buffer did not render the modified files"
    )

    instance.buffer:move_cursor(first_file_line)
    vim.api.nvim_feedkeys("V", "x", false)
    assert(wait_for(function()
      return vim.api.nvim_get_mode().mode == "V"
    end, 1000))
    vim.api.nvim_feedkeys("j", "x", false)
    assert(wait_for(function()
      return vim.fn.line(".") == first_file_line + 1
    end, 1000))

    vim.fn.confirm = function()
      return 1
    end
    vim.api.nvim_feedkeys("x", "x", false)

    wait_for(function()
      return vim.fn.readfile(root .. "/subdir/one.txt")[1] == "one"
        and vim.fn.readfile(root .. "/subdir/two.txt")[1] == "two"
    end, 1000)

    assert.are.same({ "one" }, vim.fn.readfile(root .. "/subdir/one.txt"))
    assert.are.same({ "two" }, vim.fn.readfile(root .. "/subdir/two.txt"))
  end)
end)
