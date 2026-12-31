local Ui = require("neogit.lib.ui")

describe("UI components", function()
  it("shares the component metatable while keeping text and options independent", function()
    local first = Ui.text("first", { highlight = "Comment" })
    local second = Ui.text("second")

    assert.are.equal("first", first.value)
    assert.are.equal("second", second.value)
    assert.is_nil(second:get_highlight())

    second.options.highlight = "String"
    assert.are.equal("Comment", first:get_highlight())
    assert.are.equal("String", second:get_highlight())
    assert.is_true(getmetatable(first) == getmetatable(second))
  end)
end)
