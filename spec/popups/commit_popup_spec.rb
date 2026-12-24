# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Commit Popup", :git, :nvim, :popup do
  let(:keymap) { "c" }
  let(:view) do
    [
      "Arguments                                                                       ",
      "-a Stage all modified and deleted files (--all)                                 ",
      "-e Allow empty commit (--allow-empty)                                           ",
      "-v Show diff of changes to be committed (--verbose)                             ",
      "-h Disable hooks (--no-verify)                                                  ",
      "-R Claim authorship and reset author date (--reset-author)                      ",
      "-A Override the author (--author=)                                              ",
      "-s Add Signed-off-by line (--signoff)                                           ",
      "-S Sign using gpg (--gpg-sign=)                                                 ",
      "-C Reuse commit message (--reuse-message=)                                      ",
      "                                                                                ",
      "Create        Edit HEAD   Edit        Edit and rebase    Spread across commits  ",
      "c Commit      e Extend    f Fixup     F Instant Fixup    x Absorb               ",
      "                          s Squash    S Instant Squash                          ",
      "              a Amend     A Alter                                               ",
      "                          n Augment                                             ",
      "              w Reword    W Revise                                              "
    ]
  end

  %w[-a -e -v -h -R -A -s -S -C].each { it_behaves_like "argument", it }
  %w[c x e w a f s A F S n W].each { it_behaves_like "interaction", it }

  describe "Actions" do
    describe "Create Commit" do
      before do
        File.write("example.txt", "hello, world")
        git.add("example.txt")
        nvim.refresh
      end

      it "can make a commit" do
        head = git.show("HEAD").split("\n").first

        nvim.keys("c")
        nvim.keys("commit message")
        nvim.keys("<esc>q")

        expect(git.show("HEAD").split("\n").first).not_to eq head
      end

      if ENV["CI"].nil? # Fails in GHA :'(
        context "when connected via TCP" do
          let(:nvim_mode) { :tcp }

          it "can make a commit" do
            head = git.show("HEAD").split("\n").first

            nvim.keys("c")
            nvim.keys("commit message")
            nvim.keys("<esc>q")

            expect(git.show("HEAD").split("\n").first).not_to eq head
          end
        end
      end
    end

    describe "Comment character" do
      before do
        File.write("example.txt", "hello, world")
        git.add("example.txt")
      end

      def commit_message
        nvim.keys("c")
        await { expect(nvim.lua("return vim.fn.mode()")).to eq("i") }
        nvim.keys("subject<esc><c-c><c-c>")
        await_commit
        last_message
      end

      def await_commit
        await { expect(last_message).to start_with("subject") }
        nvim.refresh # Neogit must be done with the repository before it is deleted
      end

      def last_message
        git.log(1).execute.first.message
      end

      it "keeps the help out of the message with core.commentChar=auto" do
        git.config_set("core.commentChar", "auto")
        expect(commit_message).to eq("subject")
      end

      it "keeps the help out of the message when auto picks another character" do
        git.config_set("core.commentChar", "auto")
        File.write("template", "\n#1 is fixed\nthanks")
        git.config_set("commit.template", "template")
        expect(commit_message).to eq("subject\n#1 is fixed\nthanks")
      end

      it "keeps the help out of the message with core.commentString" do
        git.config_set("core.commentString", "//")
        expect(commit_message).to eq("subject")
      end
    end

    describe "Extend" do
      before do
        File.write("example.txt", "hello, world")
        git.add("example.txt")
        git.commit("first commit")
        nvim.refresh
      end

      it "Amends previous commit without editing message" do
        expect(git.log(1).execute.first.diff_parent.patch).to eq <<~DIFF.strip
          diff --git a/example.txt b/example.txt
          deleted file mode 100644
          index 8c01d89..0000000
          --- a/example.txt
          +++ /dev/null
          @@ -1 +0,0 @@
          -hello, world
          \\ No newline at end of file
        DIFF

        File.write("example.txt", "hello, world\ngoodbye, space")
        git.add("example.txt")
        nvim.keys("e")

        expect(git.log(1).execute.first.diff_parent.patch).to eq <<~DIFF.strip
          diff --git a/example.txt b/example.txt
          deleted file mode 100644
          index cfbe699..0000000
          --- a/example.txt
          +++ /dev/null
          @@ -1,2 +0,0 @@
          -hello, world
          -goodbye, space
          \\ No newline at end of file
        DIFF
      end
    end

    describe "Reword" do
      it "Opens editor to reword a commit" do
        nvim.keys("w")
        nvim.keys("cc")
        nvim.keys("reworded!<esc>:w<cr>q")
        expect(git.log(1).execute.first.message).to eq("reworded!\ncommit message")
      end
    end

    describe "Amend" do
      before do
        File.write("example.txt", "hello, world")
        git.add("example.txt")
        git.commit("first commit")
        nvim.refresh
      end

      it "Amends previous commit and edits message" do
        expect(git.log(1).execute.first.diff_parent.patch).to eq <<~DIFF.strip
          diff --git a/example.txt b/example.txt
          deleted file mode 100644
          index 8c01d89..0000000
          --- a/example.txt
          +++ /dev/null
          @@ -1 +0,0 @@
          -hello, world
          \\ No newline at end of file
        DIFF

        File.write("example.txt", "hello, world\ngoodbye, space")
        git.add("example.txt")
        nvim.keys("accamended!<esc>:w<cr>q")

        expect(git.log(1).execute.first.message).to eq("amended!")
        expect(git.log(1).execute.first.diff_parent.patch).to eq <<~DIFF.strip
          diff --git a/example.txt b/example.txt
          deleted file mode 100644
          index cfbe699..0000000
          --- a/example.txt
          +++ /dev/null
          @@ -1,2 +0,0 @@
          -hello, world
          -goodbye, space
          \\ No newline at end of file
        DIFF
      end
    end

    # describe "Fixup" do
    # end

    # describe "Squash" do
    # end

    # describe "Augment" do
    # end

    # describe "Instant Fixup" do
    # end

    # describe "Instant Squash" do
    # end
  end
end
