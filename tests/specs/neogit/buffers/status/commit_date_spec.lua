local format = require("neogit.buffers.status.commit_date").format

describe("status commit dates", function()
  local commit = {
    rel_date = "2 hours",
    log_date = "2026-12-02 10:30",
    unix_date = "1764671400",
  }

  it("uses log_date_format even when the margin style is relative", function()
    for _, style in ipairs { 1, 2, 3 } do
      local date, width = format(commit, style, "%Y-%m-%d %H:%M")
      assert.are.same("2026-12-02 10:30", date)
      assert.are.same(16, width)
    end
  end)

  it("keeps the short relative style when log_date_format is unset", function()
    local date, width, clamp_width = format(commit, 1, nil)
    assert.are.same(" 2h", date)
    assert.are.same(3, width)
    assert.are.same(23, clamp_width)
  end)

  it("keeps local datetime style when log_date_format is unset", function()
    local date, width = format(commit, 3, nil)
    assert.are.same(os.date("%Y-%m-%d %H:%M", tonumber(commit.unix_date)), date)
    assert.are.same(16, width)
  end)
end)
