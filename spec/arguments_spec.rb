require "spec_helper"

RSpec.describe CMake::AST::Argument do
  it "escapes literal dollars, quotes and backslashes without treating them as syntax" do
    value = described_class.literal('a $x "b" \c')
    expect(value.to_source.bytes).to eq([34,97,32,92,36,120,32,92,34,98,92,34,32,92,92,99,34])
    document = CMake::AST::Document.new
    document.append_command(:message, value)
    expect(document.commands.first.arguments.first.raw).to eq(value.to_source)
  end

  it "distinguishes expressions and static words" do
    expression = '$' + '{ROOT}/file.cpp'
    expect(described_class.expression(expression).to_source).to eq(expression)
    expect(described_class.word("SDL3::SDL3").to_source).to eq("SDL3::SDL3")
    expect { described_class.word("a b") }.to raise_error(ArgumentError)
    expect { described_class.expression("a b") }.to raise_error(ArgumentError)
  end

  it "preserves command trivia when replacing and appending arguments" do
    document = CMake::AST.parse("message( old # keep\n)\n")
    command = document.commands.first
    command = document.replace_argument(command, command.arguments.first, described_class.literal("new"))
    document.append_arguments(command, described_class.word("extra"))
    expect(document.to_source).to eq("message( \"new\" extra # keep\n)\n")
  end

  it "rejects raw values and stale arguments without mutation" do
    document = CMake::AST.parse("message(old)\n")
    command = document.commands.first
    expect { document.append_arguments(command, "raw") }.to raise_error(ArgumentError)
    foreign = CMake::AST.parse("message(old)").commands.first.arguments.first
    expect { document.replace_argument(command, foreign, described_class.word("new")) }.to raise_error(CMake::AST::EditError)
    expect(document.to_source).to eq("message(old)\n")
  end
end
