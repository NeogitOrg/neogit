local util = require("tests.util.util")
local git = require("neogit.lib.git")

describe("lib.git.reflog", function()
  local cwd = vim.fn.getcwd()
  local repo

  before_each(function()
    repo = util.create_temp_dir("reflog")
    vim.api.nvim_set_current_dir(repo)
    util.system { "git", "init" }
    util.system { "ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", "signing_key" }
    vim.fn.writefile({ "test@example.com " .. vim.fn.readfile("signing_key.pub")[1] }, "allowed_signers")
    util.system { "git", "config", "gpg.format", "ssh" }
    util.system { "git", "config", "gpg.ssh.allowedSignersFile", "allowed_signers" }
    util.system { "git", "config", "user.signingkey", "./signing_key" }
    util.system { "git", "config", "user.name", "Test" }
    util.system { "git", "config", "user.email", "test@example.com" }
    util.system { "git", "commit", "-S", "--allow-empty", "-m", "signed" }
    util.system { "git", "commit", "--no-gpg-sign", "--allow-empty", "-m", "unsigned" }
    local instance = require("neogit.lib.git.repository").instance(repo)
    assert.is_true(instance:dispatch_refresh():wait(5000))
  end)

  after_each(function()
    vim.api.nvim_set_current_dir(cwd)
    vim.fn.delete(repo, "rf")
  end)

  local function hash_highlight(entry)
    local component = require("neogit.buffers.reflog_view.ui").Entry(entry, 2)
    return component.children[1].children[1]:get_highlight()
  end

  it("highlights signed and unsigned commits without changing reflog indexes", function()
    local entries = git.reflog.list("HEAD", { "--show-signature", "--max-count=256" })
    assert.are.equal(2, #entries)
    assert.are.equal(0, entries[1].index)
    assert.are.equal(1, entries[2].index)
    assert.are.equal(vim.trim(util.system { "git", "rev-parse", "HEAD@{1}" }), entries[2].oid)
    assert.are.equal("NeogitSignatureNone", hash_highlight(entries[1]))
    assert.are.equal("NeogitSignatureGood", hash_highlight(entries[2]))
  end)

  it("keeps Git's log.showSignature output out of the reflog", function()
    util.system { "git", "config", "log.showSignature", "true" }
    local options = {}
    local entries = git.reflog.list("HEAD", options)
    assert.are.equal(2, #entries)
    assert.are.equal("NeogitObjectId", hash_highlight(entries[2]))
    assert.are.same({}, options)
  end)

  it("skips verification above the log's 256 entry limit", function()
    local options = { "--show-signature", "--max-count=257" }
    local entries = git.reflog.list("HEAD", options)
    assert.is_nil(entries[2].verification_flag)
    assert.are.equal("NeogitObjectId", hash_highlight(entries[2]))
    assert.are.same({ "--show-signature", "--max-count=257" }, options)
  end)
end)
