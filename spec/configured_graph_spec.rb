require "spec_helper"
require "tmpdir"
require "open3"

RSpec.describe "Configured graph acceptance" do
  it "constructs CMake, configures it explicitly, and verifies evaluated graph facts" do
    Dir.mktmpdir do |root|
      source = File.join(root, "source")
      build = File.join(root, "build")
      FileUtils.mkdir_p(source)
      File.write(File.join(source, "core.cpp"), "int answer() { return 42; }\n")
      File.write(File.join(source, "main.cpp"), "int main() { return 0; }\n")
      document = CMake::AST::Document.new
      document.append_command(:cmake_minimum_required, "VERSION", "3.20")
      document.append_command(:project, "acceptance", "LANGUAGES", "CXX")
      document.append_command(:add_library, "core", "STATIC", "core.cpp")
      document.append_command(:add_executable, "app", "main.cpp")
      document.target("app").links.add(CMake::AST::Argument.word("core"))
      document.write(File.join(source, "CMakeLists.txt"))
      CMake::AST::FileAPI.request(build)
      stdout, stderr, status = Open3.capture3("cmake", "-S", source, "-B", build, "-DCMAKE_BUILD_TYPE=Debug")
      expect(status.success?).to be(true), stdout + stderr
      graph = CMake::AST::FileAPI.read(build)
      expected = CMake::AST::Verification::Expectations.new
      expected.target("core", type: "STATIC_LIBRARY", sources: ["core.cpp"])
      expected.target("app", type: "EXECUTABLE", sources: ["main.cpp"], dependencies: ["core"])
      expect(expected.verify(graph, configuration: "Debug").verify!.success?).to be(true)

      wrong = CMake::AST::Verification::Expectations.new
      wrong.target("app", type: "STATIC_LIBRARY", sources: ["missing.cpp"], dependencies: ["missing"])
      wrong.target("absent")
      result = wrong.verify(graph)
      expect(result.errors.length).to eq(4)
      expect { result.verify! }.to raise_error(CMake::AST::Verification::Error)
    end
  end
end
