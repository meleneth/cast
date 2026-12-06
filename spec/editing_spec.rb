require "spec_helper"

RSpec.describe "Structural editing" do
  it "replaces only the selected nested statement and keeps unrelated identity" do
    source = "# top\r\nif(A)\r\n  message(old) # keep\r\nendif()\r\nmessage(old)\r\n"
    document = CMake::AST.parse(source)
    first, second = document.commands(:message)
    document.replace(first, "message(new)")
    expect(document.to_source).to eq(source.sub("message(old)", "message(new)"))
    expect(document.commands(:message).last).to equal(second)
  end

  it "removes statements without removing surrounding trivia" do
    document = CMake::AST.parse("message(a)\n# keep\nmessage(b)\n")
    document.remove(document.commands.first)
    expect(document.to_source).to eq("\n# keep\nmessage(b)\n")
  end

  it "inserts complete blocks and keeps control delimiters intact" do
    document = CMake::AST.parse("if(A)\n  message(a)\nendif()\n")
    anchor = document.commands(:message).first
    document.insert_before(anchor, "foreach(x a)\nmessage(x)\nendforeach()")
    expect(document.each_statement.map { |n| n.is_a?(CMake::AST::Block) ? n.kind : n.name }).to eq([:if, :foreach, "message", "message"])
    expect(CMake::AST.parse(document.to_source).to_source).to eq(document.to_source)
    document.insert_after(anchor, "message(b)")
    expect(document.commands(:message).map { |c| c.arguments.first.raw }).to eq(%w[x a b])
  end

  it "moves statements between branches without cloning their identity" do
    document = CMake::AST.parse("if(A)\nmessage(a)\nelse()\nmessage(b)\nendif()\n")
    a, b = document.commands(:message)
    document.move_after(a, b)
    expect(document.commands(:message)).to eq([b, a])
    block = document.nodes.first
    expect(block.branches.first.nodes.grep(CMake::AST::Command)).to be_empty
    expect(block.branches.last.nodes.grep(CMake::AST::Command)).to eq([b, a])
  end

  it "moves a complete block without splitting it" do
    document = CMake::AST.parse("if(A)\nmessage(a)\nendif()\nmessage(b)\n")
    block = document.nodes.first
    document.move_after(block, document.commands(:message).last)
    expect(document.each_statement.to_a.last.name).to eq("message")
    expect(document.each_statement.to_a[1]).to equal(block)
    expect(document.commands.map(&:name)).to eq(%w[message if message endif])
  end

  it "rejects foreign nodes, delimiters, invalid fragments and self-descendant moves atomically" do
    document = CMake::AST.parse("if(A)\nmessage(a)\nendif()\n")
    block = document.nodes.first
    before = document.to_source
    foreign = CMake::AST.parse("message(a)").commands.first
    expect { document.remove(foreign) }.to raise_error(CMake::AST::EditError)
    expect { document.remove(block.opening) }.to raise_error(CMake::AST::EditError)
    expect { document.move_before(block, document.commands(:message).first) }.to raise_error(CMake::AST::EditError)
    expect { document.replace(block, "endif()") }.to raise_error(CMake::AST::ParseError)
    expect { document.replace(block, "message(a)\nmessage(b)") }.to raise_error(CMake::AST::EditError)
    expect(document.to_source).to eq(before)
    expect(document.nodes.first).to equal(block)
  end

  it "rejects edits that swallow unrelated commands in a line comment" do
    document = CMake::AST.parse("message(a) message(b)\n")
    before = document.to_source
    expect { document.replace(document.commands.first, "message(c) # comment") }.to raise_error(CMake::AST::EditError)
    expect(document.to_source).to eq(before)
  end

  it "preserves template mode across edits" do
    document = CMake::AST.parse("@PACKAGE_INIT@\nmessage(a)\n", template: true)
    document.replace(document.commands.first, "message(b)")
    expect(document.to_source).to eq("@PACKAGE_INIT@\nmessage(b)\n")
  end
end
