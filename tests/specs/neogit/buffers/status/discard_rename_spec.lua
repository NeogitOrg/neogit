local eq = assert.are.same
local actions = require("neogit.buffers.status.actions")
local git = require("neogit.lib.git")
local input = require("neogit.lib.input")
local notification = require("neogit.lib.notification")
local util = require("tests.util.util")

local function run(...)
  return vim.trim(util.system { "git", ... })
end

local function discard(mode)
  assert.is_true(git.repo:dispatch_refresh():wait(5000))
  local items = git.repo.state.staged.items
  eq("R", items[1].mode)
  local section = { name = "staged", items = items }
  local item = mode == "file" and items[1] or nil
  if item then
    item.first = vim.fn.line(".")
  end
  local ui = {
    get_selection = function()
      return { section = section, sections = { section }, items = items, item = item }
    end,
    item_hunks = function()
      return {}
    end,
  }
  local action = mode == "visual" and actions.v_discard or actions.n_discard
  local task = action { buffer = { ui = ui }, dispatch_refresh = function() end }()
  assert.is_true(task:wait(5000))
end

describe("status discard", function()
  local fs_lstat = vim.uv.fs_lstat
  local original_dir, repo_dir, get_permission, warn, warning

  before_each(function()
    original_dir = vim.fn.getcwd()
    repo_dir = util.create_temp_dir("discard")
    vim.api.nvim_set_current_dir(repo_dir)
    run("init", "-b", "master")
    run("config", "user.name", "Neogit Test")
    run("config", "user.email", "test@neogit-test.test")
    vim.fn.writefile({ "first", "second", "third", "fourth" }, "original")
    run("add", "original")
    run("commit", "-m", "initial")
    require("neogit").setup {}
    require("neogit.lib.git.repository").instance(repo_dir)
    warn, warning = notification.warn, nil
    notification.warn = function(message)
      warning = message
    end
    get_permission = input.get_permission
    input.get_permission = function()
      return true
    end
  end)

  after_each(function()
    vim.uv.fs_lstat = fs_lstat
    notification.warn = warn
    input.get_permission = get_permission
    vim.api.nvim_set_current_dir(original_dir)
    vim.fn.delete(repo_dir, "rf")
  end)

  for _, mode in ipairs { "file", "visual", "section" } do
    describe(mode .. " discard", function()
      before_each(function()
        run("mv", "original", "renamed")
      end)

      it("undoes a rename of a symlink to a directory", function()
        vim.fn.delete("renamed")
        vim.fn.mkdir("target")
        assert(vim.uv.fs_symlink("target", "original", { dir = true }))
        run("add", "-A")
        run("commit", "-m", "track a directory symlink")
        run("mv", "original", "renamed")
        discard(mode)
        eq("target", vim.uv.fs_readlink("original"))
        eq("", run("status", "--porcelain"))
      end)

      for path, code in pairs { original = "EACCES", renamed = "EIO" } do
        it("refuses to undo a rename when stat fails for " .. path, function()
          local tree = run("write-tree")
          local contents = vim.fn.readfile("renamed")
          input.get_permission = function()
            vim.uv.fs_lstat = function(name, ...)
              if name == vim.fs.joinpath(repo_dir, path) then
                return nil, code, code
              end
              return fs_lstat(name, ...)
            end
            return true
          end
          discard(mode)
          eq(tree, run("write-tree"))
          eq(contents, vim.fn.readfile("renamed"))
          assert.is_nil(fs_lstat("original"))
          assert.matches(path, warning)
        end)
      end

      it("restores a clean rename", function()
        discard(mode)
        eq("", run("status", "--porcelain"))
        eq(run("show", "HEAD:original"), run("show", ":original"))
      end)

      it("preserves staged and unstaged edits independently", function()
        vim.fn.writefile({ "staged" }, "renamed", "a")
        run("add", "renamed")
        local staged = run("rev-parse", ":renamed")
        vim.fn.writefile({ "unstaged" }, "renamed", "a")
        local contents = vim.fn.readfile("renamed")
        discard(mode)
        eq(staged, run("rev-parse", ":original"))
        eq(contents, vim.fn.readfile("original"))
        eq("MM original", run("status", "--porcelain"))
      end)

      it("leaves a deleted file as an unstaged deletion at its original path", function()
        vim.fn.delete("renamed")
        discard(mode)
        eq("", run("diff", "--cached", "--name-only"))
        eq("D\toriginal", run("diff", "--name-status"))
      end)

      it("preserves staged edits and an unstaged deletion", function()
        vim.fn.writefile({ "staged" }, "renamed", "a")
        run("add", "renamed")
        local staged = run("rev-parse", ":renamed")
        vim.fn.delete("renamed")
        discard(mode)
        eq(staged, run("rev-parse", ":original"))
        eq("MD original", run("status", "--porcelain"))
      end)

      it("refuses to overwrite a recreated original", function()
        vim.fn.writefile({ "unsaved work" }, "original")
        local tree = run("write-tree")
        discard(mode)
        eq(tree, run("write-tree"))
        eq({ "unsaved work" }, vim.fn.readfile("original"))
        assert.matches("original", warning)
      end)

      it("refuses to move the renamed file into a directory at the original path", function()
        vim.fn.mkdir("original")
        vim.fn.writefile({ "untracked" }, "original/keep")
        local tree = run("write-tree")
        local contents = vim.fn.readfile("renamed")
        discard(mode)
        eq(tree, run("write-tree"))
        eq({ "keep" }, vim.fn.readdir("original"))
        eq({ "untracked" }, vim.fn.readfile("original/keep"))
        eq(contents, vim.fn.readfile("renamed"))
        assert.matches("original", warning)
      end)

      it("refuses to overwrite a dangling symlink at the original path", function()
        assert(vim.uv.fs_symlink("missing", "original"))
        local tree = run("write-tree")
        local contents = vim.fn.readfile("renamed")
        discard(mode)
        eq(tree, run("write-tree"))
        eq("missing", vim.uv.fs_readlink("original"))
        eq(contents, vim.fn.readfile("renamed"))
        assert.matches("original", warning)
      end)

      it("preserves a directory replacing the destination", function()
        vim.fn.delete("renamed")
        vim.fn.mkdir("renamed")
        vim.fn.writefile({ "untracked" }, "renamed/keep")
        local tree = run("write-tree")
        discard(mode)
        eq(tree, run("write-tree"))
        eq({ "untracked" }, vim.fn.readfile("renamed/keep"))
        assert.matches("renamed", warning)
      end)
    end)
  end

  it("recreates the original parent directory", function()
    vim.fn.mkdir("sub")
    run("mv", "original", "sub/file")
    run("commit", "-m", "move into subdirectory")
    run("mv", "sub/file", "renamed")
    vim.fn.delete("sub", "d")
    discard("file")
    eq("", run("status", "--porcelain"))
    eq(1, vim.fn.filereadable("sub/file"))
  end)

  for _, mode in ipairs { "visual", "section" } do
    it("checks all renames before " .. mode .. " discard", function()
      vim.fn.writefile({ "other" }, "other")
      run("add", "other")
      run("commit", "-m", "add another file")
      run("mv", "other", "aaa")
      run("mv", "original", "zzz")
      vim.fn.writefile({ "unsaved work" }, "original")
      local tree = run("write-tree")
      discard(mode)
      eq(tree, run("write-tree"))
      eq({ "other" }, vim.fn.readfile("aaa"))
      eq({ "unsaved work" }, vim.fn.readfile("original"))
      assert.matches("original", warning)
    end)
  end
end)
