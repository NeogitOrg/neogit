local util = require("tests.util.util")

describe("log view", function()
  local original_cwd

  before_each(function()
    original_cwd = vim.fn.getcwd()
  end)

  after_each(function()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype:match("^Neogit") then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end

    vim.cmd.cd(vim.fn.fnameescape(original_cwd))

    local state = require("neogit.lib.state")
    if state.loaded then
      state._reset()
    end
  end)

  local function git(...)
    return util.system {
      "git",
      "-c",
      "user.name=Neogit Test",
      "-c",
      "user.email=test@neogit-test.test",
      ...,
    }
  end

  local function commit_file(filename, message)
    vim.fn.writefile({ message }, filename)
    git("add", filename)
    git("commit", "-m", message)
  end

  -- `side` leaves master at "base" and is merged after "master 2", so its line is still open in the graph
  -- where the first three commits end.
  local function prepare_repo()
    local repo_dir = util.create_temp_dir("log-view-more-history")
    vim.cmd.cd(vim.fn.fnameescape(repo_dir))
    git("init", "--initial-branch", "master")

    commit_file("a.txt", "base")
    commit_file("a.txt", "master 1")
    commit_file("a.txt", "master 2")
    git("checkout", "-b", "side", "HEAD~2")
    commit_file("b.txt", "side 1")
    commit_file("b.txt", "side 2")
    git("checkout", "master")
    git("merge", "--no-ff", "-m", "merge side", "side")
    commit_file("a.txt", "master 3")
  end

  ---@return string[] lines of the log view, once it shows `subject`
  local function log_lines(subject)
    local lines
    assert.is_true(vim.wait(3000, function()
      if vim.bo.filetype ~= "NeogitLogView" then
        return false
      end

      lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
      return table.concat(lines, "\n"):find(subject, 1, true) ~= nil
    end, 20))

    return lines
  end

  local function open_log(args)
    require("neogit").action("log", "log_current", args)()
  end

  local function close_log()
    require("neogit.buffers.log_view").instance:close()
  end

  --- Presses `+` and waits until the log view has listed the log again
  local function show_more_history()
    local log_view = require("neogit.buffers.log_view").instance
    local fetch_func = log_view.fetch_func
    local fetched = false
    log_view.fetch_func = function(...)
      local commits = fetch_func(...)
      fetched = true
      return commits
    end

    vim.api.nvim_feedkeys("+", "x", false)
    assert.is_true(vim.wait(3000, function()
      return fetched
    end, 20))

    log_view.fetch_func = fetch_func
  end

  it("highlights the active folded commit through the author and time columns", function()
    prepare_repo()
    require("neogit").setup { remember_settings = false, log_date_format = "%H:%M" }
    open_log { "--max-count=3" }
    log_lines("master 3")
    local win = vim.api.nvim_get_current_win()
    local line = vim.fn.search("master 3$", "w")
    assert.are.equal(line, vim.fn.foldclosed(line))

    local function attributes()
      vim.fn.winrestview { topline = 1 }
      vim.cmd("redraw!")
      local start = vim.fn.screenpos(win, line, 1)
      local right = vim.fn.win_screenpos(win)[2] + vim.api.nvim_win_get_width(win) - 1
      local text, attrs = {}, {}
      for col = start.col, right do
        table.insert(text, vim.fn.screenstring(start.row, col))
        attrs[col] = vim.fn.screenattr(start.row, col)
      end
      assert.matches("master 3%s+Neogit Test%s+%d%d:%d%d", table.concat(text))
      return attrs
    end

    local before = attributes()
    local head = vim.trim(git("rev-parse", "HEAD"))
    require("neogit.buffers.commit_view").new(head):open("split")
    vim.api.nvim_set_current_win(win)
    local after = attributes()
    for col, attr in pairs(before) do
      assert.is_not_nil(after[col])
      assert.are_not.equal(attr, after[col], "screen column " .. col)
    end
  end)

  for _, graph_style in ipairs { "ascii", "unicode", "kitty" } do
    it("shows more history as one log with the " .. graph_style .. " graph", function()
      prepare_repo()
      require("neogit").setup { remember_settings = false, graph_style = graph_style }

      open_log { "--max-count=7", "--graph" }
      local whole_log = log_lines("base")
      close_log()

      open_log { "--max-count=3", "--graph" }
      local first_page = log_lines("master 3")
      assert.is_nil(table.concat(first_page, "\n"):find("base", 1, true))

      show_more_history()
      show_more_history()

      assert.are.same(whole_log, log_lines("base"))
    end)
  end

  it("does not repeat the log of a file when asked for more history", function()
    prepare_repo()
    require("neogit").setup { remember_settings = false }

    vim.cmd.edit("b.txt")
    vim.cmd("NeogitLogCurrent")
    local lines = log_lines("side 1")

    show_more_history()

    assert.are.same(lines, log_lines("side 1"))
  end)
end)
