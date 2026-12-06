require "spec_helper"

RSpec.describe "CMake package templates" do
  let(:source) { "@PACKAGE_INIT@\ninclude(\"@PACKAGE_LIBDIR@/targets.cmake\")\n" }

  it "preserves a standalone substitution as a distinct node" do
    document = CMake::AST.parse(source, template: true)
    expect(document.nodes.first.kind).to eq(:placeholder)
    expect(document.nodes.first.raw).to eq("@PACKAGE_INIT@")
    expect(document.commands(:include).length).to eq(1)
    expect(document.to_source).to eq(source)
  end

  it "does not silently accept template substitutions in regular CMake" do
    expect { CMake::AST.parse(source) }.to raise_error(CMake::AST::ParseError)
  end
end
