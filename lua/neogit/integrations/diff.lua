local config = require("neogit.config")

local M = {}

local adapters = {
  diffview = "neogit.integrations.diffview",
  codediff = "neogit.integrations.codediff",
  diffbandit = "neogit.integrations.diffbandit",
}

function M.get(conflict)
  local adapter = adapters[config.get_diff_viewer(conflict)]
  if adapter then
    return require(adapter)
  end
end

function M.open(...)
  local adapter = M.get()
  if adapter then
    adapter.open(...)
  end
end

return M
