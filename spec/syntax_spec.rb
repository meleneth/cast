require "spec_helper"

RSpec.describe CMake::AST do
  it "round trips bytes and preserves comments, bracket arguments and nesting" do
    source = "# comment\r\n#[=[ block ) ]=]\r\nIF((A AND B) OR C)\r\n  message([==[x # )]==] \"hé\\\"llo\" a\\ b)\r\nendif()\r\n".b
    document = described_class.parse(source)
    expect(document.to_source).to eq(source)
    expect(document.commands(:if).length).to eq(1)
    expect(document.commands(:message).first.arguments.map(&:kind)).to eq(%i[bracket quoted unquoted])
    expect(document.commands(:message).first.arguments.first.raw).to eq("[==[x # )]==]")
  end

  it "preserves empty files and trailing trivia" do
    ["", " \t\n# end", "message()  # trailing"].each do |source|
      expect(described_class.parse(source).to_source).to eq(source)
    end
  end

  it "rejects malformed input with byte offsets" do
    ["message(", "message(\"oops)", "message([=[oops)", "unexpected", "#[=[oops"].each do |source|
      expect { described_class.parse(source) }.to raise_error(CMake::AST::ParseError) { |error|
        expect(error.offset).to be_a(Integer)
      }
    end
  end

  it "constructs commands using the same model as parsing" do
    document = CMake::AST::Document.new
    command = document.append_command(:project, "example", "LANGUAGES", "CXX")
    expect(command).to be_a(CMake::AST::Command)
    expect(document.to_source).to eq("project(example LANGUAGES CXX)\n")
    expect(described_class.parse(document.to_source).commands.first.arguments.map(&:raw)).to eq(command.arguments.map(&:raw))
  end

  it "rejects injection through raw argument boundaries" do
    document = CMake::AST::Document.new
    expect { document.append_command(:message, "x y") }.to raise_error(ArgumentError)
    expect { document.append_command(:message, "x)\nother(") }.to raise_error(ArgumentError)
    expect(document.to_source).to eq("")
  end
end
