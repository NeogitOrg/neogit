local util = require("neogit.lib.util")

local M = {}

--- Format the date shown beside a commit in the status buffer.
---@param commit table
---@param margin_date_style integer 1 = relative short, 2 = relative long, 3 = local datetime
---@param log_date_format? string
---@return string date
---@return integer date_width
---@return integer clamp_width
function M.format(commit, margin_date_style, log_date_format)
  local clamp_width = 30 -- to avoid having too much space when relative date is short

  if log_date_format ~= nil then
    return commit.log_date, 16, clamp_width
  end

  local date
  local rel_date
  local date_width = 10

  if commit.rel_date:match(" years?,") then
    rel_date, _ = commit.rel_date:gsub(" years?,", "y")
    rel_date = rel_date .. " "
  elseif commit.rel_date:match("^%d ") then
    rel_date = " " .. commit.rel_date
  else
    rel_date = commit.rel_date
  end

  if margin_date_style == 1 then -- relative date (short)
    local unpacked = vim.split(rel_date, " ")

    -- above, we added a space if the rel_date started with a single number
    -- we get the last two elements to deal with that
    local date_number = unpacked[#unpacked - 1]
    local date_quantifier = unpacked[#unpacked]
    if date_quantifier:match("months?") then
      date_quantifier = date_quantifier:gsub("m", "M") -- to distinguish from minutes
    end

    -- add back the space if we have a single number
    local left_pad
    if #unpacked > 2 then
      left_pad = " "
    else
      left_pad = ""
    end

    date = left_pad .. date_number .. util.str_first_char(date_quantifier)
    date_width = 3
    clamp_width = 23
  elseif margin_date_style == 2 then -- relative date (long)
    date = rel_date
    date_width = 10
  else -- local iso date
    -- we get the unix date to be able to convert the date to the local timezone
    date = os.date("%Y-%m-%d %H:%M", commit.unix_date)
    date_width = 16
  end

  return date, date_width, clamp_width
end

return M
