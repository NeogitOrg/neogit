local eq = assert.are.same
local actions = require("neogit.buffers.status.actions")
local git = require("neogit.lib.git")
local input = require("neogit.lib.input")
local util = require("tests.util.util")

local function run(...)
  return vim.trim(util.system { "git", ... })
end

local function discard(action, name, items)
  local section = { name = name, items = items }
  local ui = {
    get_selection = function()
      return { section = section, sections = { section }, items = items }
    end,
    item_hunks = function()
      return {}
    end,
  }
  local task = action { buffer = { ui = ui }, dispatch_refresh = function() end }()
  assert.is_true(task:wait(5000))
end

local function create_stashes(count)
  for i = count - 1, 0, -1 do
    vim.fn.writefile({ tostring(i) }, "original")
    run("stash", "push", "-m", tostring(i))
  end
  assert.is_true(git.repo:dispatch_refresh():wait(5000))
  return git.repo.state.stashes.items
end

describe("status discard", function()
  local original_dir, repo_dir, get_permission

  before_each(function()
    original_dir = vim.fn.getcwd()
    repo_dir = util.create_temp_dir("discard")
    vim.api.nvim_set_current_dir(repo_dir)
    run("init", "-b", "master")
    run("config", "user.name", "Neogit Test")
    run("config", "user.email", "test@neogit-test.test")
    vim.fn.writefile({ "base" }, "original")
    run("add", "original")
    run("commit", "-m", "initial")
    require("neogit").setup {}
    require("neogit.lib.git.repository").instance(repo_dir)
    get_permission = input.get_permission
    input.get_permission = function()
      return true
    end
  end)

  after_each(function()
    input.get_permission = get_permission
    vim.api.nvim_set_current_dir(original_dir)
    vim.fn.delete(repo_dir, "rf")
  end)

  it("drops only the selected stashes across the single-digit boundary", function()
    local items = create_stashes(12)
    local expected = vim.split(run("stash", "list", "--format=%H"), "\n")
    eq(12, #expected)
    -- Lua arrays are one-based. Only stash@{9} and stash@{10} should disappear.
    table.remove(expected, 11)
    table.remove(expected, 10)

    discard(actions.v_discard, "stashes", { items[10], items[11] })
    eq(expected, vim.split(run("stash", "list", "--format=%H"), "\n"))
  end)

  it("drops every stash when discarding the section heading", function()
    local items = create_stashes(3)
    discard(actions.n_discard, "stashes", items)
    eq("", run("stash", "list"))
  end)
end)
