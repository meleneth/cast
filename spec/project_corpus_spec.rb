require "spec_helper"
require "json"
require "digest"

RSpec.describe "Real-world CMake corpus" do
  root = File.expand_path("..", __dir__)
  manifest = JSON.parse(File.read(File.join(root, "spec/fixtures/projects/manifest.json")))

  it "contains exactly the recorded fixture set" do
    actual = Dir.glob(File.join(root, "spec/fixtures/projects/**/*")).select { |p| File.file?(p) && !p.end_with?("/manifest.json") }
    expect(actual.map { |p| p.delete_prefix(root + "/") }.sort).to eq(manifest.map { |e| e.fetch("fixture") }.sort)
    expect(manifest).not_to be_empty
  end

  manifest.each do |entry|
    it "round trips #{entry.fetch('repository')}/#{entry.fetch('path')} byte for byte" do
      source = File.binread(File.join(root, entry.fetch("fixture")))
      expect(Digest::SHA1.hexdigest("blob #{source.bytesize}\0".b + source)).to eq(entry.fetch("blob_sha"))
      document = CMake::AST.parse(source, template: entry.fetch("category", "project") == "template")
      expect(document.commands).not_to be_empty
      expect(document.to_source).to eq(source)
    end
  end
end
