local util = require("neogit.lib.util")

local Commit = require("neogit.buffers.common").CommitEntry
local Graph = require("neogit.buffers.common").CommitGraph

local Ui = require("neogit.lib.ui")
local text = Ui.text
local col = Ui.col
local row = Ui.row

local M = {}

---@param commits CommitLogEntry[]
---@param remotes string[]
---@param args table
---@param has_more? boolean
---@return table
function M.View(commits, remotes, args, has_more)
  args.details = true

  local graph_padding = 0
  for _, commit in ipairs(commits) do
    if commit.abbreviated_commit then
      graph_padding = #commit.abbreviated_commit + 1
      break
    end
  end

  local graph = util.filter_map(commits, function(commit)
    if commit.oid then
      return Commit(commit, remotes, args)
    elseif args.graph then
      return Graph(commit, graph_padding)
    end
  end)

  table.insert(graph, 1, col { row { text("") } })

  if not has_more then
    return graph
  end

  table.insert(
    graph,
    col {
      row {
        text.highlight("NeogitGraphBoldBlue")("Type"),
        text.highlight("NeogitGraphBoldCyan")(" + "),
        text.highlight("NeogitGraphBoldBlue")("to show more history"),
      },
    }
  )

  return graph
end

return M
