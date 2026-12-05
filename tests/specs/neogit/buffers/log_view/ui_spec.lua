local ui = require("neogit.buffers.log_view.ui")

describe("log view ui", function()
  it("renders graph-only lines before the first commit", function()
    local graph = {
      { text = "|", color = "Gray" },
      { text = "/", color = "Gray" },
    }
    local commits = {
      { graph = graph },
      {
        oid = "1234567890abcdef1234567890abcdef12345678",
        abbreviated_commit = "1234567",
        graph = graph,
        ref_name = "",
        rel_date = "1 day",
        author_name = "Neogit Test",
        author_email = "test@example.com",
        author_date = "2026-01-01",
        committer_name = "Neogit Test",
        committer_email = "test@example.com",
        committer_date = "2026-01-01",
        subject = "commit subject",
        body = "",
      },
    }

    assert.has_no_errors(function()
      ui.View(commits, {}, { graph = true, decorate = false })
    end)
  end)
end)
