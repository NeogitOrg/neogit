local git = require("neogit.lib.git")

---@class NeogitGitConfig
local M = {}

---@class ConfigEntry
---@field value string
---@field name string
---@field scope string Scope reported by `git config --show-scope`, e.g. local/global/system/command
local ConfigEntry = {}
ConfigEntry.__index = ConfigEntry

---@param name string
---@return ConfigEntry
function ConfigEntry.new(name, value, scope)
  return setmetatable({
    name = name,
    value = value or "",
    scope = scope,
  }, ConfigEntry)
end

---@return string
function ConfigEntry:type()
  if self.value == "true" or self.value == "false" then
    return "boolean"
  elseif tonumber(self.value) then
    return "number"
  else
    return "string"
  end
end

---@return boolean
function ConfigEntry:is_set()
  return self.value ~= ""
end

---@return boolean
function ConfigEntry:is_unset()
  return not self:is_set()
end

---@return boolean|number|string|nil
function ConfigEntry:read()
  if self:is_unset() then
    return nil
  end

  if self:type() == "boolean" then
    return self.value == "true"
  elseif self:type() == "number" then
    return tonumber(self.value)
  else
    return self.value
  end
end

---@return nil
function ConfigEntry:update(value)
  if not value or value == "" then
    if self:is_set() then
      M.unset(self.name)
    end
  else
    M.set(self.name, value)
  end
end

---@return self
function ConfigEntry:refresh()
  if self.scope == "local" then
    self.value = M.get_local(self.name).value
  elseif self.scope == "global" then
    self.value = M.get_global(self.name).value
  else
    self.value = M.get(self.name).value
  end

  return self
end

---@return table<string, ConfigEntry>
local function config()
  local result = {}

  local out = vim.split(
    table.concat(git.cli.config.list.null._local.call({ hidden = true, remove_ansi = false }).stdout, "\0"),
    "\n"
  )
  for _, option in ipairs(out) do
    local key, value = unpack(vim.split(option, "\0"))

    if key ~= "" then
      result[key] = ConfigEntry.new(key, value, "local")
    end
  end

  return result
end

---@return ConfigEntry
function M.get(key)
  -- Unscoped lookup, so system config, `git -c` and includes apply exactly as git resolves them
  local result = git.cli.config.show_scope.get(key).call({ hidden = true, ignore_error = true }).stdout[1]
  local scope, value = (result or ""):match("^(%w+)\t(.*)$")
  return ConfigEntry.new(key, value, scope or "local")
end

---@return ConfigEntry
function M.get_global(key)
  local result =
    git.cli.config.global.includes.get(key).call({ hidden = true, ignore_error = true }).stdout[1]
  return ConfigEntry.new(key, result, "global")
end

---@return ConfigEntry
function M.get_local(key)
  local result =
    git.cli.config._local.includes.get(key).call({ hidden = true, ignore_error = true }).stdout[1]
  return ConfigEntry.new(key, result, "local")
end

function M.get_matching(pattern)
  local matches = {}
  for key, value in pairs(config()) do
    if key:match(pattern) then
      matches[key] = value
    end
  end

  return matches
end

---Returns all values set for a multi-valued key (e.g. remote.<name>.fetch).
---@param key string
---@return string[]
function M.get_all_values(key)
  return git.cli.config.get_all(key).call({ hidden = true, ignore_error = true }).stdout
end

-- The characters git tries for `core.commentChar = auto`, in order
local auto_comment_chars = vim.split("#;@!$%^&|:", "")

---Finds what git starts comment lines with in a file it opened in the editor.
---@param lines string[] Content of the file
---@return string
function M.comment_prefix(lines)
  -- core.commentString is another name for core.commentChar. Git uses whichever is set last.
  local result = git.cli.config
    .args("--get-regexp", [[^core\.comment(char|string)$]])
    .call({ hidden = true, ignore_error = true }).stdout
  local prefix = (result[#result] or ""):match("^%S+ (.+)$") or "#"
  if prefix:lower() ~= "auto" then
    return prefix
  end

  -- The comments follow the message, and contain lines with nothing but the character
  for i = #lines, 1, -1 do
    if vim.tbl_contains(auto_comment_chars, lines[i]) then
      return lines[i]
    end
  end

  -- No comments (commit.status = false), so pick the character like git does
  for _, char in ipairs(auto_comment_chars) do
    local used = vim.iter(lines):any(function(line)
      return vim.startswith(line, char)
    end)

    if not used then
      return char
    end
  end

  return "#"
end

function M.set(key, value)
  if not value or value == "" then
    M.unset(key)
  else
    git.cli.config.set(key, value).call()
  end
end

function M.unset(key)
  -- Unsetting a value that isn't set results in an error.
  if not M.get(key):is_set() then
    return
  end

  git.cli.config.unset(key).call { ignore_error = true }
end

return M
