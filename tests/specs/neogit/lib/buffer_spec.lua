local eq = assert.are.same
local Buffer = require("neogit.lib.buffer")
local Ui = require("neogit.lib.ui")

describe("buffer decorations", function()
  local buffer
  local original_window
  local unfocused_window
  local replacement_buffer

  local function extmarks(namespace)
    return vim.api.nvim_buf_get_extmarks(buffer.handle, buffer:get_namespace_id(namespace), 0, -1, {})
  end

  before_each(function()
    original_window = vim.api.nvim_get_current_win()
  end)

  after_each(function()
    if original_window and vim.api.nvim_win_is_valid(original_window) then
      vim.api.nvim_set_current_win(original_window)
    end

    if unfocused_window and vim.api.nvim_win_is_valid(unfocused_window) then
      vim.api.nvim_win_close(unfocused_window, true)
    end

    if buffer then
      buffer:set_decorations("ActiveItem", {})
      if vim.api.nvim_buf_is_valid(buffer.handle) then
        vim.api.nvim_buf_delete(buffer.handle, { force = true })
      end
    end

    if replacement_buffer and vim.api.nvim_buf_is_valid(replacement_buffer) then
      vim.api.nvim_buf_delete(replacement_buffer, { force = true })
    end
  end)

  it("allows decorated buffers to be collected after they are wiped", function()
    local refs = setmetatable({}, { __mode = "v" })
    buffer = Buffer.create {
      name = "NeogitDecorationLifetimeTest",
      kind = "split",
      active_item_highlight = true,
      context_highlight = true,
      foldmarkers = true,
    }
    buffer:create_namespace("CustomProvider")
    do
      local owner = buffer
      buffer:set_decorations("CustomProvider", {
        on_start = function()
          return owner:is_valid()
        end,
      })
    end

    refs[1] = buffer
    vim.api.nvim_buf_delete(buffer.handle, { force = true })
    buffer = nil

    collectgarbage("collect")
    assert.is_true(refs[1] == nil)
  end)

  it("does not accumulate active item highlights while unfocused", function()
    local active_item = { oid = require("neogit.buffers.commit_view").current_oid() }
    buffer = Buffer.create {
      name = "NeogitActiveItemHighlightTest",
      kind = "split",
      bufhidden = "hide",
      active_item_highlight = true,
      render = function()
        return {
          Ui.row({ Ui.text("active item") }, { item = active_item }),
        }
      end,
    }

    vim.cmd.vnew()
    unfocused_window = vim.api.nvim_get_current_win()
    for _ = 1, 3 do
      vim.cmd("redraw!")

      local marks = extmarks("ActiveItem")
      eq(1, #marks)
      eq({ 0, 0 }, { marks[1][2], marks[1][3] })
    end
  end)

  it("only decorates its owning buffer", function()
    local active_item = { oid = require("neogit.buffers.commit_view").current_oid() }
    buffer = Buffer.create {
      name = "NeogitActiveItemOwnerTest",
      kind = "split",
      bufhidden = "hide",
      active_item_highlight = true,
      render = function()
        return {
          Ui.row({ Ui.text("active item") }, { item = active_item }),
        }
      end,
    }

    replacement_buffer = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(buffer.win_handle, replacement_buffer)
    buffer:clear_namespace("ActiveItem")
    vim.cmd("redraw!")

    eq(0, #extmarks("ActiveItem"))
  end)

  it("clears a namespace while another buffer is focused", function()
    buffer = Buffer.create {
      name = "NeogitUnfocusedNamespaceClearTest",
      kind = "split",
      bufhidden = "hide",
      render = function()
        return { Ui.text("highlighted line") }
      end,
    }
    buffer:create_namespace("Test")
    buffer:add_line_highlight(0, "NeogitActiveItem", { namespace = "Test" })

    vim.api.nvim_set_current_win(original_window)
    assert.is_false(buffer:is_focused())
    buffer:clear_namespace("Test")

    eq(0, #extmarks("Test"))
  end)
end)

describe("Buffer.from_name", function()
  local original_cwd
  local handles = {}

  before_each(function()
    original_cwd = vim.fn.getcwd()
  end)

  after_each(function()
    vim.cmd.cd(vim.fn.fnameescape(original_cwd))
    for _, handle in ipairs(handles) do
      if vim.api.nvim_buf_is_valid(handle) then
        vim.api.nvim_buf_delete(handle, { force = true })
      end
    end
    handles = {}
  end)

  local function from_name_in(dir, name)
    vim.cmd.cd(vim.fn.fnameescape(dir))
    local buffer = Buffer.from_name(name)
    table.insert(handles, buffer.handle)
    return buffer
  end

  it("does not reuse a buffer with the same name from another directory", function()
    local first_dir = vim.fn.tempname()
    local second_dir = vim.fn.tempname()
    vim.fn.mkdir(first_dir, "p")
    vim.fn.mkdir(second_dir, "p")

    local first = from_name_in(first_dir, "NeogitFromNameTest")
    local second = from_name_in(second_dir, "NeogitFromNameTest")

    assert.are_not.equal(first.handle, second.handle)
    eq(first.handle, from_name_in(first_dir, "NeogitFromNameTest").handle)
    eq(second.handle, from_name_in(second_dir, "NeogitFromNameTest").handle)
  end)
end)

describe("buffer filetype and window options", function()
  local original_rtp
  local temp_dir
  local handles = {}

  before_each(function()
    original_rtp = vim.o.runtimepath
    temp_dir = vim.fn.tempname()
  end)

  after_each(function()
    vim.o.runtimepath = original_rtp
    for _, handle in ipairs(handles) do
      if vim.api.nvim_buf_is_valid(handle) then
        vim.api.nvim_buf_delete(handle, { force = true })
      end
    end
    handles = {}
    vim.fn.delete(temp_dir, "rf")
  end)

  it("lets ftplugin override default wrap without changing unmodified filetypes", function()
    vim.fn.mkdir(temp_dir .. "/after/ftplugin", "p")
    vim.fn.writefile({ "vim.opt_local.wrap = true" }, temp_dir .. "/after/ftplugin/gitcommit.lua")
    vim.opt.runtimepath:append(temp_dir .. "/after")

    local commit_buf = Buffer.create { name = "NeogitCommitWrapTest", filetype = "gitcommit" }
    table.insert(handles, commit_buf.handle)
    eq(true, commit_buf:get_window_option("wrap"))

    local status_buf = Buffer.create { name = "NeogitWrapDefaultTest", filetype = "NeogitStatus" }
    table.insert(handles, status_buf.handle)
    eq(false, status_buf:get_window_option("wrap"))
  end)
end)

describe("context highlights", function()
  local Diff = require("neogit.buffers.common").Diff
  local buffer

  local function diff(file)
    local lines = { "@@ -1 +1 @@", "-a", "+b", "@@ -9 +9 @@", "-c", "+d" }
    return {
      kind = "modified",
      file = file,
      info = {},
      lines = lines,
      pager_contents = { { "-a", "+b" }, { "-c", "+d" } },
      hunks = { { diff_from = 1, diff_to = 3 }, { diff_from = 4, diff_to = 6 } },
    }
  end

  local function highlights(cursor)
    vim.api.nvim_win_set_cursor(0, { cursor, 0 })
    vim.cmd("redraw!")

    local groups = {}
    local ns = buffer:get_namespace_id("ViewContext")
    for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buffer.handle, ns, 0, -1, { details = true })) do
      groups[mark[2] + 1] = mark[4].hl_group
    end
    return groups
  end

  before_each(function()
    require("neogit").setup {}
    buffer = Buffer.create {
      name = "NeogitContextHighlightTest",
      kind = "split",
      context_highlight = true,
      render = function()
        return { Diff(diff("one")), Diff(diff("two")) }
      end,
    }
  end)

  after_each(function()
    buffer:set_decorations("ViewContext", {})
    vim.api.nvim_buf_delete(buffer.handle, { force = true })
  end)

  it("highlights the header of the diff around the current hunk", function()
    -- Each diff is a header followed by two hunks of three lines
    eq({
      [1] = "NeogitDiffHeaderHighlight",
      [2] = "NeogitHunkHeaderCursor",
      [3] = "NeogitDiffDeleteHighlight",
      [4] = "NeogitDiffAddHighlight",
    }, highlights(2))

    eq({
      [1] = "NeogitDiffHeaderHighlight",
      [5] = "NeogitHunkHeaderHighlight",
      [6] = "NeogitDiffDeleteCursor",
      [7] = "NeogitDiffAddHighlight",
    }, highlights(6))

    eq({
      [8] = "NeogitDiffHeaderHighlight",
      [9] = "NeogitHunkHeaderHighlight",
      [10] = "NeogitDiffDeleteHighlight",
      [11] = "NeogitDiffAddCursor",
    }, highlights(11))
  end)

  it("uses the cursor highlight when the cursor is on the diff header", function()
    local groups = highlights(8)
    eq("NeogitDiffHeaderCursor", groups[8])
    eq("NeogitHunkHeaderHighlight", groups[9])
    eq(nil, groups[1])
    assert.is_false(vim.tbl_isempty(vim.api.nvim_get_hl(0, { name = "NeogitDiffHeaderCursor" })))
  end)

  it("does not highlight the diff header when hunk highlighting is disabled", function()
    vim.b[buffer.handle].neogit_disable_hunk_highlight = true
    eq({ [6] = "NeogitDiffDeleteCursor" }, highlights(6))
  end)
end)
