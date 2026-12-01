local Popup = require("neogit.lib.popup")

describe("popup keypad mappings", function()
  local original_getcharstr

  local function keypad_key(key)
    return vim.api.nvim_replace_termcodes(key, true, true, true)
  end

  local function build_popup(key, key_prefix)
    return Popup.builder()
      :name("NeogitPopupKeypadSpec")
      :switch(key, "test-switch", "Test switch", { key_prefix = key_prefix, persisted = false })
      :build()
  end

  before_each(function()
    original_getcharstr = vim.fn.getcharstr
  end)

  after_each(function()
    vim.fn.getcharstr = original_getcharstr
  end)

  it("accepts keypad minus as a switch prefix", function()
    local popup = build_popup("h")
    local mappings = popup:mappings()

    assert.is_function(mappings.n["<kMinus>"])

    vim.fn.getcharstr = function()
      return "h"
    end
    mappings.n["<kMinus>"]()

    assert.is_true(popup.state.args[1].enabled)
  end)

  it("accepts keypad equal as an option prefix", function()
    local popup =
      Popup.builder():name("NeogitPopupKeypadSpec"):option("o", "test-option", "", "Test option"):build()
    local mappings = popup:mappings()

    assert.is_function(mappings.n["<kEqual>"])
  end)

  it("accepts keypad plus for a custom switch prefix", function()
    local popup = build_popup("h", "+")
    local mappings = popup:mappings()

    assert.is_function(mappings.n["<kPlus>"])

    vim.fn.getcharstr = function()
      return "h"
    end
    mappings.n["<kPlus>"]()

    assert.is_true(popup.state.args[1].enabled)
  end)

  it("normalizes a keypad key entered after a prefix", function()
    local popup = build_popup("-")
    local mappings = popup:mappings()

    vim.fn.getcharstr = function()
      return keypad_key("<kMinus>")
    end
    mappings.n["-"]()

    assert.is_true(popup.state.args[1].enabled)
  end)
end)
