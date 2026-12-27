local git = require("neogit.lib.git")
local Path = require("neogit.lib.path")
local util = require("neogit.lib.util")
local crlf = "\r\n"
local lf = "\n"

---@param path string
---@return string
local function eol_character(path)
  local _, output = next(git.cli["ls-files"].eol.files(path).call { await = true }.stdout)

  if output ~= nil then
    local _, _, match = output:find("i/(%w+)")

    if match ~= nil then
      if match == 'crlf' then
        return crlf
      elseif match == 'lf' then
        return lf
      end
    end
  end

  -- Handle the `mixed` line ending case OR lack of a file in the index by deferring to platform defaults for EOL
  -- or by reading the current working file and determining its line ending that way
  if not Path:new(path):exists() then
    return (vim.fn.has("win32") == 1 or vim.fn.has("win64") == 1) and crlf or lf
  end
  local lines = vim.fn.readfile(path, "b", 1)
  if lines[1] and lines[1]:find("\r") then
    return crlf
  else
    return lf
  end
end

---@class NeogitGitIndex
local M = {}

---Generates a patch that can be applied to index
---@param hunk Hunk
---@param opts table|nil
---@return string
function M.generate_patch(hunk, opts)
  opts = opts or { reverse = false }

  local reverse = opts.reverse

  local from = opts.from or 1
  local to = opts.to or (hunk.diff_to - hunk.diff_from)

  assert(from <= to, string.format("from must be less than or equal to to %d %d", from, to))

  local diff_content = {}
  local len_start = hunk.index_len
  local len_offset = 0
  local readd_line

  local first_added
  for k = from, to do
    local selected = hunk.lines[k]
    if selected and vim.startswith(selected, "+") then
      first_added = selected:sub(2)
      break
    end
  end

  for k, line in pairs(hunk.lines) do
    local operand, l = line:match("^([+ -])(.*)")
    if operand == "+" or operand == "-" then
      if from <= k and k <= to then
        len_offset = len_offset + (operand == "+" and 1 or -1)
        table.insert(diff_content, line)
      else
        -- If we want to apply the patch normally, we need to include every `-` line we skip as a normal line,
        -- since we want to keep that line.
        if not reverse then
          if operand == "-" then
            -- A kept last line without a final newline can't stay context when selected lines are added
            -- after it: git would glue the first added line to it. Remove it, and add it back with a newline
            -- unless the selected lines already start with it.
            if k < from and first_added and vim.startswith(hunk.lines[k + 1] or "", "\\") then
              table.insert(diff_content, line)
              len_offset = len_offset - 1
              if first_added ~= l then
                readd_line = "+" .. l
                len_offset = len_offset + 1
              end
            else
              table.insert(diff_content, " " .. l)
            end
          end
          -- If we want to apply the patch in reverse, we need to include every `+` line we skip as a normal line, since
          -- it's unchanged as far as the diff is concerned and should not be reversed.
          -- We also need to adapt the original line offset based on if we skip or not
        elseif reverse then
          if operand == "+" then
            table.insert(diff_content, " " .. l)
          end
          len_start = len_start + (operand == "-" and -1 or 1)
        end
      end
    elseif reverse and vim.startswith(line, "\\") and vim.startswith(hunk.lines[k - 1] or "", "-") then
      -- The marker belongs to the preceding removal. Restore it only if that line
      -- returns at EOF, otherwise Git joins it to the first kept addition.
      local restore_at_eof = from <= k - 1 and k - 1 <= to
      for i = to + 1, #hunk.lines do
        if vim.startswith(hunk.lines[i], "+") then
          restore_at_eof = false
          break
        end
      end
      if restore_at_eof then
        table.insert(diff_content, line)
      end
    else
      table.insert(diff_content, line)
      if readd_line then
        table.insert(diff_content, readd_line)
        readd_line = nil
      end
    end
  end

  table.insert(
    diff_content,
    1,
    string.format("@@ -%d,%d +%d,%d @@", hunk.index_from, len_start, hunk.index_from, len_start + len_offset)
  )

  local worktree_root = git.repo.worktree_root
  assert(hunk.file, "hunk has no filepath")

  local path = Path:new(hunk.file):make_relative(worktree_root)
  local eol = eol_character(path)

  table.insert(diff_content, 1, string.format("+++ b/%s", path))
  table.insert(diff_content, 1, string.format("--- a/%s", path))
  table.insert(diff_content, eol)

  local patch = table.concat(diff_content, eol)
  if reverse and eol == "\r\n" then
    -- Git removes only the LF before a no-newline marker. A CR here would become file content.
    patch = patch:gsub("\r\n\\", "\n\\")
  end

  return patch
end

---@param patch string diff generated with M.generate_patch
---@param opts table
---@return table
function M.apply(patch, opts)
  opts = opts or { reverse = false, cached = false, index = false }

  local cmd = git.cli.apply

  if opts.reverse then
    cmd = cmd.reverse
  end

  if opts.cached then
    cmd = cmd.cached
  end

  if opts.index then
    cmd = cmd.index
  end

  return cmd.ignore_space_change.with_patch(patch).call { await = true }
end

---@param file string path relative to the repository root
---@return boolean
local function has_unstaged_changes(file)
  return #git.cli.diff.name_only.files(file).call({ hidden = true }).stdout > 0
end

---Reverses a patch of staged changes in the index and the worktree. Unlike `apply --index`, this works when the
---file also has unstaged changes, and keeps them.
---@param patch string diff generated with M.generate_patch
---@param file string path relative to the repository root
function M.discard_staged_patch(patch, file)
  if has_unstaged_changes(file) then
    if M.apply(patch, { reverse = true, cached = true }):success() then
      M.apply(patch, { reverse = true })
    end
  else
    M.apply(patch, { reverse = true, index = true })
  end
end

---Discards the staged changes of modified files, keeping any unstaged changes made on top of them.
---@param items StatusItem[]
function M.discard_staged(items)
  local unchanged = {}
  for _, item in ipairs(items) do
    if has_unstaged_changes(item.name) then
      -- Written by git to a file, so the patch keeps its exact bytes (e.g. CRLF line endings)
      local patch = vim.fn.tempname()
      git.cli.diff.no_ext_diff.no_textconv.cached.binary
        .args("--output=" .. patch)
        .files(item.name)
        .call { hidden = true }
      if git.cli.apply.reverse.cached.args("--whitespace=nowarn", patch).call({ await = true }):success() then
        git.cli.apply.reverse.args("--whitespace=nowarn", patch).call { await = true }
      end
      vim.fn.delete(patch)
    else
      table.insert(unchanged, item.escaped_path)
    end
  end

  if #unchanged > 0 then
    M.reset(unchanged)
    M.checkout(unchanged)
  end
end

function M.add(files)
  return git.cli.add.files(unpack(files)).call { await = true }
end

function M.checkout(files)
  return git.cli.checkout.files(unpack(files)).call { await = true }
end

function M.reset(files)
  return git.cli.reset.files(unpack(files)).call { await = true }
end

function M.reset_HEAD(...)
  return git.cli.reset.args("HEAD").arg_list({ ... }).call { await = true }
end

function M.checkout_unstaged()
  local items = util.map(git.repo.state.unstaged.items, function(item)
    return item.name
  end)

  return git.cli.checkout.files(unpack(items)).call { await = true }
end

---Creates a temp index from a revision and calls the provided function with the index path
---@param revision string Revision to create a temp index from
---@param fn fun(index: string): nil
function M.with_temp_index(revision, fn)
  assert(revision, "temp index requires a revision")
  assert(fn, "Pass a function to call with temp index")

  local tmp_index = Path:new(vim.uv.os_tmpdir(), ("index.neogit.%s"):format(revision))
  git.cli["read-tree"].index_output(tmp_index:absolute()).args(revision).call { hidden = true }
  assert(tmp_index:exists(), "Failed to create temp index")

  fn(tmp_index:absolute())

  tmp_index:rm()
  assert(not tmp_index:exists(), "Failed to remove temp index")
end

-- Make sure the index is in sync as git-status skips it
-- Do this manually since the `cli` add --no-optional-locks
function M.update()
  require("neogit.process")
    .new({
      cmd = { "git", "update-index", "-q", "--refresh" },
      on_error = function(_)
        return false
      end,
      suppress_console = true,
      git_hook = false,
      user_command = false,
    })
    :spawn_async()
end

local function timestamp()
  local now = os.date("!*t")
  return string.format("%s-%s-%sT%s.%s.%s", now.year, now.month, now.day, now.hour, now.min, now.sec)
end

-- https://gist.github.com/chx/3a694c2a077451e3d446f85546bb9278
-- Capture state of index as reflog entry
function M.create_backup()
  git.cli.add.update.call { hidden = true, await = true }
  local result =
    git.cli.commit.allow_empty.message("Hard reset backup").call { hidden = true, await = true, pty = true }
  if result:success() then
    git.cli["update-ref"].args("refs/backups/" .. timestamp(), "HEAD").call { hidden = true, await = true }
    git.cli.reset.hard.args("HEAD~1").call { hidden = true, await = true }
  end
end

return M
