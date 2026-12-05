# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"
require Rails.root.join("lib", "release", "main").to_s

describe Release::WorldMonad do
  subject(:releaser) { Release::Main.new([]) }

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) { example.run }
    end
  end

  before { allow(releaser).to receive(:puts) }

  context "in dry-run mode" do
    before { releaser.dry_run = true }

    it "does not run commands" do
      releaser.send(:execute, "touch executed")

      expect(File).not_to exist("executed")
    end

    it "runs commands meant to run also on dry-run" do
      releaser.send(:execute, "touch executed", also_on_dry_run: true)

      expect(File).to exist("executed")
    end

    it "passes checks without running them" do
      expect(releaser.send(:execute_check, "false")).to be true
    end

    it "evaluates checks meant to run also on dry-run" do
      expect(releaser.send(:execute_check, "false", also_on_dry_run: true)).to be false
    end
  end
end
