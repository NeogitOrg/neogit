local eq = assert.are.same
local config = require("neogit.config")
local commit_view = require("neogit.buffers.commit_view")
local status = require("neogit.buffers.status")
local util = require("tests.util.util")

local function git(dir, args)
  local cmd = { "git" }
  vim.list_extend(cmd, args)

  local result = vim.system(cmd, { cwd = dir, text = true }):wait()
  eq(0, result.code, result.stderr)

  return vim.trim(result.stdout)
end

local function commit(dir, message)
  git(dir, {
    "-c",
    "user.name=Neogit Test",
    "-c",
    "user.email=neogit-test@example.invalid",
    "commit",
    "-qm",
    message,
  })
end

local function create_repo()
  local dir = util.create_temp_dir("floating-status-repo")
  git(dir, { "init", "-q", "-b", "master" })
  vim.fn.writefile({ "one" }, dir .. "/file.txt")
  git(dir, { "add", "file.txt" })
  commit(dir, "first commit")
  vim.fn.writefile({ "one", "two" }, dir .. "/file.txt")
  git(dir, { "add", "file.txt" })
  commit(dir, "second commit")

  return dir, git(dir, { "rev-parse", "HEAD" })
end

local function wait_for_status(instance)
  vim.wait(2000, function()
    return instance.buffer ~= nil and instance.buffer:is_visible() and instance.buffer:line_count() > 5
  end, 20)

  assert(instance.buffer, "status buffer was not created")
  assert(instance.buffer:is_visible(), "status buffer is not visible")
end

local function open_status(dir, kind)
  require("neogit").open { cwd = dir, kind = kind }
  local instance = status.instance(dir)
  assert(instance, "status instance was not registered")
  wait_for_status(instance)
  return instance, require("neogit.lib.git.repository").instance(dir)
end

local function press_enter_on_commit(instance, dir)
  local short_oid = git(dir, { "rev-parse", "--short", "HEAD" })
  local line_number
  for index, line in ipairs(instance.buffer:get_lines(0, -1, false)) do
    if line:find(short_oid, 1, true) then
      line_number = index
      break
    end
  end

  assert(line_number, "commit was not rendered in status buffer")
  vim.api.nvim_set_current_win(instance.buffer.win_handle)
  vim.api.nvim_win_set_cursor(instance.buffer.win_handle, { line_number, 0 })
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)

  vim.wait(2000, function()
    return commit_view.is_open()
  end, 20)
  assert(commit_view.is_open(), "commit view did not open")
end

describe("status buffer commit navigation", function()
  local original_commit_view_kind
  local repo
  local repo_instance
  local status_instance

  local function close_instance(instance)
    if not instance or not instance.buffer then
      return
    end

    local buffer = instance.buffer
    local window = buffer.win_handle
    local handle = buffer.handle
    instance:close()
    vim.wait(1000, function()
      return not vim.api.nvim_win_is_valid(window) and not vim.api.nvim_buf_is_valid(handle)
    end, 20)
  end

  before_each(function()
    original_commit_view_kind = config.values.commit_view.kind
    repo = nil
    repo_instance = nil
    status_instance = nil
  end)

  after_each(function()
    close_instance(commit_view.instance)
    close_instance(status_instance)

    if repo_instance then
      vim.wait(2000, function()
        return not repo_instance:is_refreshing()
      end, 20)
    end

    vim.cmd("cd " .. vim.fn.fnameescape(util.project_dir))
    vim.cmd("lcd " .. vim.fn.fnameescape(util.project_dir))
    vim.wait(100)

    config.values.commit_view.kind = original_commit_view_kind

    if repo then
      vim.fn.delete(repo, "rf")
    end
  end)

  it("closes a floating status window when opening a commit in a split", function()
    local head_oid
    repo, head_oid = create_repo()
    config.values.commit_view.kind = "vsplit"

    local original_window = vim.api.nvim_get_current_win()
    status_instance, repo_instance = open_status(repo, "floating")
    local status_window = status_instance.buffer.win_handle

    press_enter_on_commit(status_instance, repo)

    vim.wait(1000, function()
      return not vim.api.nvim_win_is_valid(status_window)
    end, 20)

    local view = commit_view.instance
    eq(head_oid, view.commit_info.oid)
    eq("vsplit", view.buffer.kind)
    eq(view.buffer.handle, vim.api.nvim_win_get_buf(0))
    assert.is_false(vim.api.nvim_win_is_valid(status_window))
    assert.is_true(vim.api.nvim_win_is_valid(original_window))

    view:close()
    vim.wait(1000, function()
      return vim.api.nvim_get_current_win() == original_window
    end, 20)
    eq(original_window, vim.api.nvim_get_current_win())
  end)

  it("keeps a nonfloating status window visible when opening a commit in a split", function()
    local head_oid
    repo, head_oid = create_repo()
    config.values.commit_view.kind = "vsplit"

    status_instance, repo_instance = open_status(repo, "split")
    local status_window = status_instance.buffer.win_handle

    press_enter_on_commit(status_instance, repo)

    local view = commit_view.instance
    eq(head_oid, view.commit_info.oid)
    eq("vsplit", view.buffer.kind)
    assert.is_true(vim.api.nvim_win_is_valid(status_window))
    assert.is_true(status_instance.buffer:is_visible())
  end)

  it("keeps a floating status window visible when opening a floating commit view", function()
    local head_oid
    repo, head_oid = create_repo()
    config.values.commit_view.kind = "floating"

    status_instance, repo_instance = open_status(repo, "floating")
    local status_window = status_instance.buffer.win_handle

    press_enter_on_commit(status_instance, repo)

    local view = commit_view.instance
    eq(head_oid, view.commit_info.oid)
    eq("floating", view.buffer.kind)
    assert.is_true(vim.api.nvim_win_is_valid(status_window))
    assert.is_true(status_instance.buffer:is_visible())
  end)
end)
