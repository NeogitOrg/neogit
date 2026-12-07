# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Push Popup", :git, :nvim, :popup, :with_remote_origin do
  let(:keymap) { "P" }

  let(:view) do
    [
      "Arguments                                                                       ",
      "-f Force with lease (--force-with-lease)                                        ",
      "-F Force (--force)                                                              ",
      "-h Disable hooks (--no-verify)                                                  ",
      "-d Dry run (--dry-run)                                                          ",
      "-u Set the upstream before pushing (--set-upstream)                             ",
      "-T Include all tags (--tags)                                                    ",
      "-t Include related annotated tags (--follow-tags)                               ",
      "                                                                                ",
      "Push master to                  Push                  Configure                 ",
      "p pushRemote, setting that      o another branch      C Set variables...        ",
      "u @{upstream}, creating it      r explicit refspec                              ",
      "e elsewhere                     m matching branches                             ",
      "                                T a tag                                         ",
      "                                t all tags                                      "
    ]
  end

  %w[-f -F -u -h -d].each { it_behaves_like "argument", it }
  %w[p u e o r m T t C].each { it_behaves_like "interaction", it }

  describe "Actions" do
    describe "Push to branch.pushRemote" do
      context "when branch.pushRemote is unset" do
        it "sets branch.pushRemote" do
          nvim.keys("p")
          expect(git.config_get("branch.master.pushRemote").value).to eq("origin")
        end

        it "pushes local commits to remote" do
          File.write("example.txt", "hello, world")
          git.add("example.txt")
          nvim.refresh

          nvim.keys("p")
          expect(git.show("HEAD").split[1]).to eq(
            git.branch_list("#{git.remote_list.first.name}/#{git.current_branch}").first.target_oid
          )
        end
      end

      context "when remote has diverged" do
        it "prompts the user to force push (yes)" do
          File.write("example.txt", "hello, world")
          git.add("example.txt")
          git.commit("commit A")
          nvim.refresh

          nvim.keys("p")
          # nvim.keys("XhHEAD^<cr>") TODO
          `git reset --hard HEAD^`
          File.write("example.txt", "hello, world, again")
          git.add("example.txt")
          git.commit("commit B")

          nvim.confirm(true)
          nvim.keys("Pp")

          expect(git.show("HEAD").split[1]).to eq(
            git.branch_list("#{git.remote_list.first.name}/#{git.current_branch}").first.target_oid
          )
        end

        it "prompts the user to force push (no)" do
          File.write("example.txt", "hello, world")
          git.add("example.txt")
          git.commit("commit A")
          nvim.refresh

          nvim.keys("p")
          # nvim.keys("XhHEAD^<cr>") TODO
          `git reset --hard HEAD^`
          File.write("example.txt", "hello, world, again")
          git.add("example.txt")
          git.commit("commit B")

          nvim.confirm(false)
          nvim.keys("Pp")

          expect(git.show("HEAD").split[1]).not_to eq(
            git.branch_list("#{git.remote_list.first.name}/#{git.current_branch}").first.target_oid
          )
        end
      end
    end

    describe "Push to elsewhere" do
      it "pushes the current branch to the chosen remote branch" do
        git.push("origin", "master")
        git.checkout("feature", new_branch: true)
        File.write("example.txt", "hello, world")
        git.add("example.txt")
        git.commit("commit A")
        nvim.refresh

        nvim.keys("e")
        nvim.keys("origin/master<cr>")
        await do
          expect(git.branch_list("origin/master").first.target_oid).to eq(git.show("HEAD").split[1])
        end
      end
    end
  end
end
