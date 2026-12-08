local M = {}
local diff = require("neogit.integrations.diff")
local FuzzyFinderBuffer = require("neogit.buffers.fuzzy_finder")
local util = require("neogit.lib.util")
local git = require("neogit.lib.git")
local input = require("neogit.lib.input")

-- aka "dwim" = do what I mean
function M.this(popup)
  popup:close()

  local item = popup:get_env("item")
  local section = popup:get_env("section")

  if section and section.name and item and item.name then
    diff.open(section.name, item.name, { only = true })
  elseif section and section.name then
    diff.open(section.name, nil, { only = true })
  elseif item and type(item.name) == "string" then
    diff.open("range", item.name .. "..HEAD")
  end
end

function M.this_to_HEAD(popup)
  popup:close()

  local item = popup:get_env("item")
  if item then
    if item.name then
      diff.open("range", item.name .. "..HEAD")
    end
  end
end

function M.range(popup)
  local commit
  local item = popup:get_env("item")
  local section = popup:get_env("section")
  if section and (section.name == "log" or section.name == "recent") then
    commit = item and item.name
  end

  local options = util.deduplicate(
    util.merge(
      commit and { commit } or {},
      { git.branch.current() or "HEAD" },
      git.branch.get_all_branches(false),
      git.tag.list(),
      git.refs.heads()
    )
  )

  local range_from = FuzzyFinderBuffer.new(options):open_async {
    prompt_prefix = "Diff for range from",
    refocus_status = false,
  }

  if not range_from then
    return
  end

  local range_to = FuzzyFinderBuffer.new(options)
    :open_async { prompt_prefix = "Diff from " .. range_from .. " to", refocus_status = false }
  if not range_to then
    return
  end

  local choices = {
    "&1. Range (a..b)",
    "&2. Symmetric Difference (a...b)",
    "&3. Cancel",
  }
  local choice = input.get_choice("Select type", { values = choices, default = #choices })

  popup:close()
  if choice == "1" then
    diff.open("range", range_from .. ".." .. range_to)
  elseif choice == "2" then
    diff.open("range", range_from .. "..." .. range_to)
  end
end

function M.worktree(popup)
  popup:close()
  diff.open("worktree")
end

function M.staged(popup)
  popup:close()
  diff.open("staged", nil, { only = true })
end

function M.unstaged(popup)
  popup:close()
  diff.open("unstaged", nil, { only = true })
end

function M.stash(popup)
  popup:close()

  local selected = FuzzyFinderBuffer.new(git.stash.list()):open_async { refocus_status = false }
  if selected then
    diff.open("stashes", selected)
  end
end

function M.commit(popup)
  popup:close()

  local options = util.merge(git.refs.list_branches(), git.refs.list_tags(), git.refs.heads())

  local selected = FuzzyFinderBuffer.new(options):open_async { refocus_status = false }
  if selected then
    diff.open("commit", selected)
  end
end

return M
