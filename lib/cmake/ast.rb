require_relative "ast/version"
require_relative "ast/syntax"
require_relative "ast/parser"
require_relative "ast/document"

module CMake
  module AST
    def self.parse(source, template: false)
      Document.new(Parser.new(source, template: template).parse)
    end

    def self.parse_file(path, template: File.extname(path) == ".in")
      parse(File.binread(path), template: template)
    end
  end
end
