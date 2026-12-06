require "spec_helper"

RSpec.describe "Nested control flow" do
  it "groups nested blocks and branches without changing source order or bytes" do
    source = "# root\r\nIF(A)\r\n  foreach(x a b)\r\n    message(${x})\r\n  endforeach()\r\nelseif(B)\r\n  # branch\r\nelse()\r\n  block()\r\n  endblock()\r\nendif()\r\n"
    document = CMake::AST.parse(source)
    outer = document.nodes.grep(CMake::AST::Block).fetch(0)
    expect(outer.kind).to eq(:if)
    expect(outer.offset).to eq(8)
    expect(outer.branches.map { |b| b.header.name.downcase }).to eq(%w[if elseif else])
    expect(outer.branches.first.nodes.grep(CMake::AST::Block).first.kind).to eq(:foreach)
    expect(document.commands.map { |c| c.name.downcase }).to eq(%w[if foreach message endforeach elseif else block endblock endif])
    expect(document.to_source).to eq(source)
  end

  it "groups every supported block kind" do
    %w[if foreach while function macro block].each do |name|
      source = "#{name}(x)\nend#{name}()\n"
      expect(CMake::AST.parse(source).nodes.first.kind).to eq(name.to_sym)
    end
  end

  it "rejects mismatched, orphaned, duplicated and unclosed delimiters" do
    ["endif()", "if(A)\nendwhile()", "if(A)\nelse()\nelseif(B)\nendif()", "if(A)\nelse()\nelse()\nendif()", "foreach(x a)", "function(f)\nelse()\nendfunction()"].each do |source|
      expect { CMake::AST.parse(source) }.to raise_error(CMake::AST::ParseError)
    end
  end

  it "constructs complete blocks and rejects incomplete edits atomically" do
    document = CMake::AST::Document.new
    block = document.append_block("if(A)\nmessage(ok)\nendif()")
    expect(block).to be_a(CMake::AST::Block)
    expect(document.to_source).to eq("if(A)\nmessage(ok)\nendif()\n")
    before = document.to_source
    expect { document.append_block("if(A)") }.to raise_error(CMake::AST::ParseError)
    expect { document.append_command(:endif) }.to raise_error(ArgumentError)
    expect(document.to_source).to eq(before)
  end
end
