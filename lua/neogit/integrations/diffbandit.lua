local git = require("neogit.lib.git")
local notification = require("neogit.lib.notification")

local M = {}

local modes = {
  staged = "staged",
  unstaged = "unstaged",
  untracked = "unstaged",
  merge = "all",
  worktree = "all",
}

local function open_worktree(viewer, root, section, item, only)
  local opts = {
    root = root,
    mode = modes[section],
  }

  if section == "unstaged" then
    opts.include_untracked = false
  end

  if only and type(item) == "string" then
    return viewer.git_file(vim.fs.joinpath(root, item), opts)
  end

  if section == "untracked" then
    opts.pathspecs = vim.tbl_map(function(file)
      return ":(literal)" .. file.name
    end, git.repo.state.untracked.items)
    if #opts.pathspecs == 0 then
      return nil, "no untracked files"
    end
  end

  return viewer.git_panel(opts)
end

local function open_revision(viewer, root, section, item)
  if section == "range" and type(item) == "string" then
    local base, separator, target = item:match("^(.-)(%.%.%.?)(.+)$")
    if base and base ~= "" then
      return viewer.git_compare(base, target, { root = root, direct = separator == ".." })
    end
  elseif section == "log" or section == "recent" or (section and section:match("unmerged$")) then
    if type(item) == "table" and #item >= 2 then
      return viewer.git_compare(item[1], item[#item], { root = root, direct = true })
    elseif type(item) == "string" then
      return viewer.git_commit(item, { root = root })
    end
  elseif section == "commit" and type(item) == "string" then
    return viewer.git_commit(item, { root = root })
  end

  return nil, "unsupported diff selection"
end

local function refresh_on_close(viewer, repo)
  local session = viewer.get_session and viewer.get_session()
  if not session then
    return
  end

  vim.api.nvim_create_autocmd("User", {
    pattern = "DiffBanditSessionClose",
    callback = function(event)
      if not event.data or event.data.id ~= session.id or event.data.tabpage ~= session.tabpage then
        return
      end

      vim.schedule(function()
        if git.repo == repo then
          require("neogit.watcher").instance(repo.worktree_root):dispatch_refresh()
        end
      end)

      return true
    end,
  })
end

---@param section string
---@param item string|string[]|nil
---@param opts table|nil
function M.open(section, item, opts)
  local ok, viewer = pcall(require, "diffbandit")
  if not ok then
    notification.error("DiffBandit is unavailable")
    return
  end

  local repo = git.repo
  local root = repo.worktree_root
  if not root or root == "" then
    notification.error("DiffBandit: Git worktree root is unavailable")
    return
  end

  local session, err
  if modes[section] then
    session, err = open_worktree(viewer, root, section, item, opts and opts.only)
    if session then
      refresh_on_close(viewer, repo)
    end
  else
    session, err = open_revision(viewer, root, section, item)
  end

  if not session then
    notification.warn("DiffBandit: " .. (err or "could not open diff"))
  end
end

return M
