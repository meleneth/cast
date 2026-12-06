require "spec_helper"

RSpec.describe "Static target editing" do
  it "adds sources, links and compile features idempotently for identical spellings" do
    document = CMake::AST.parse("add_executable(game main.cpp)\n")
    target = document.target("game")
    target.sources.add("extra.cpp")
    target.sources.add("other.cpp")
    target.sources.add("extra.cpp")
    target.links.private.add(CMake::AST::Argument.word("SDL3::SDL3"))
    target.compile_features.add(CMake::AST::Argument.word("cxx_std_20"))
    expect(document.to_source).to eq("add_executable(game main.cpp)\ntarget_sources(game PRIVATE \"extra.cpp\" \"other.cpp\")\ntarget_link_libraries(game PRIVATE SDL3::SDL3)\ntarget_compile_features(game PRIVATE cxx_std_20)\n")
  end

  it "rejects conditional declarations, aliases, and mixed scope signatures" do
    [
      "if(A)\nadd_library(game a.cpp)\nendif()\n",
      "add_library(game ALIAS other)\n",
      "add_library(game a.cpp)\ntarget_sources(game PRIVATE a.cpp PUBLIC b.cpp)\n",
      "add_library(game a.cpp)\nif(A)\ntarget_sources(game PRIVATE b.cpp)\nendif()\n",
      "add_library(game a.cpp)\ntarget_sources(game PRIVATE FILE_SET HEADERS FILES a.hpp)\n",
      "add_library(game a.cpp)\ntarget_sources(\"game\" PRIVATE a.cpp)\n"
    ].each do |source|
      document = CMake::AST.parse(source)
      expect { document.target("game").sources.add("c.cpp") }.to raise_error(CMake::AST::EditError)
      expect(document.to_source).to eq(source)
    end
  end

  it "requires interface scope for interface libraries" do
    document = CMake::AST.parse("add_library(game INTERFACE)\n")
    target = document.target("game")
    expect { target.links.add("dependency") }.to raise_error(CMake::AST::EditError)
    target.links.interface.add("dependency")
    expect(document.to_source).to eq("add_library(game INTERFACE)\ntarget_link_libraries(game INTERFACE \"dependency\")\n")
  end

  it "rejects scope keywords passed as values" do
    document = CMake::AST.parse("add_library(game a.cpp)\n")
    expect { document.target("game").links.add("PUBLIC") }.to raise_error(CMake::AST::EditError)
    expect(document.commands(:target_link_libraries)).to be_empty
  end
end
