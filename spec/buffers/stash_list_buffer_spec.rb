# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Stash list Buffer", :git, :nvim do
  before do
    create_file("1")
    git.add("1")
    git.commit("test")
    create_file("1", content: "hello world")
    git.stash_push(message: "test")
    nvim.refresh
  end

  it "renders, raising no errors" do
    nvim.keys("Zl")
    expect(nvim.screen[1]).to eq(" Stashes (1)                                                                    ")
    expect(nvim.screen[2]).to match(/\Astash@\{0\} On (main|master): test\s+\d+ seconds? ago\s*\z/)

    expect(nvim.errors).to be_empty
    expect(nvim.filetype).to eq("NeogitStashView")
  end

  it "can open CommitView" do
    nvim.keys("Zl<enter>")
    expect(nvim.errors).to be_empty
    expect(nvim.filetype).to eq("NeogitCommitView")
  end

  context "with several stashes" do
    before do
      %w[second third fourth].each do |name|
        File.write("1", name)
        git.stash_push(message: name)
      end

      nvim.refresh
      nvim.confirm(true)
      nvim.keys("Zl")
      await { expect(nvim.screen[5]).to start_with("stash@{3} On master: test ") }
    end

    def stash_messages
      `git stash list --format=%gs`.lines.map { |line| line.split(": ").last.strip }
    end

    it "lists the remaining stashes after dropping one" do
      nvim.keys("ggx")

      await { expect(nvim.screen[1]).to start_with(" Stashes (3) ") }
      expect(stash_messages).to eq(%w[third second test])
      expect(nvim.screen[2]).to match(/\Astash@\{0\} On master: third /)
      expect(nvim.screen[4]).to match(/\Astash@\{2\} On master: test /)
      expect(nvim.errors).to be_empty
    end

    it "drops the stash under the cursor after another one was dropped" do
      nvim.keys("ggx")
      await { expect(stash_messages).to eq(%w[third second test]) }

      nvim.keys("/third<cr>x")
      await { expect(stash_messages).to eq(%w[second test]) }
    end

    it "drops the stash under the cursor after another one was popped" do
      nvim.keys("ggA")
      await { expect(stash_messages).to eq(%w[third second test]) }
      expect(File.read("1")).to eq("fourth")

      nvim.keys("/third<cr>x")
      await { expect(stash_messages).to eq(%w[second test]) }
    end

    it "drops the stash under the cursor after dropping a selection" do
      nvim.keys("ggVjx")
      await { expect(stash_messages).to eq(%w[second test]) }

      nvim.keys("/second<cr>x")
      await { expect(stash_messages).to eq(%w[test]) }
    end

    it "can drop every stash" do
      nvim.keys("ggVGx")

      await { expect(nvim.screen[1]).to start_with(" Stashes (0) ") }
      expect(stash_messages).to be_empty
      expect(nvim.errors).to be_empty
    end
  end
end
