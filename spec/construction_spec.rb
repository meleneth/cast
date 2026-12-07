require "spec_helper"

RSpec.describe "Formatted command construction" do
  let(:document) { CMake::AST::Document.new }
  let(:arg) { CMake::AST::Argument }

  it "constructs a multiline command with typed arguments and exact trivia" do
    document.append_command(:include, "cmake/CPM.cmake")
    command = document.append_command(:CPMAddPackage, blank_before: true, lines: [
      [arg.word("NAME"), arg.word("example")],
      [arg.word("OPTIONS")],
      [arg.literal("EXAMPLE_TESTS OFF")]
    ])
    expect(document.to_source).to eq(<<~CMAKE)
      include(cmake/CPM.cmake)

      CPMAddPackage(
        NAME example
        OPTIONS
        "EXAMPLE_TESTS OFF"
      )
    CMAKE
    expect(command.arguments.map(&:raw)).to eq(["NAME", "example", "OPTIONS", '"EXAMPLE_TESTS OFF"'])
    expect(CMake::AST.parse(document.to_source).to_source).to eq(document.to_source)
  end

  it "keeps inline arguments and rejects argument boundary changes atomically" do
    document.append_command(:target_sources, "app", "PRIVATE", lines: [["main.cpp"]])
    expect(document.to_source).to eq("target_sources(app PRIVATE\n  main.cpp\n)\n")
    before = document.to_source
    expect { document.append_command(:message, lines: [["two words"]]) }.to raise_error(ArgumentError)
    expect(document.to_source).to eq(before)
  end
end
