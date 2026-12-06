require_relative "lib/cmake/ast/version"
Gem::Specification.new do |s|
  s.name = "cmake-ast"
  s.version = CMake::AST::VERSION
  s.authors = ["Meleneth"]
  s.summary = "Lossless CMake syntax manipulation"
  s.homepage = "https://github.com/meleneth/cast"
  s.required_ruby_version = ">= 3.2"
  s.files = Dir["lib/**/*.rb", "exe/*", "README.md"]
  s.bindir = "exe"
  s.executables = ["cmake-ast"]
  s.require_paths = ["lib"]
end
