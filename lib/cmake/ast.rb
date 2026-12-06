require_relative "ast/version"
require_relative "ast/syntax"
require_relative "ast/parser"
require_relative "ast/document"

module CMake
  module AST
    def self.parse(source)
      Document.new(Parser.new(source).parse)
    end

    def self.parse_file(path)
      parse(File.binread(path))
    end
  end
end
