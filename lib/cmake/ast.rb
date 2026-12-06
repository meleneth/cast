require_relative "ast/version"
require_relative "ast/syntax"
require_relative "ast/parser"
require_relative "ast/document"
require_relative "ast/structure"

module CMake
  module AST
    def self.parse(source, template: false)
      Document.new(Structure.new(Parser.new(source, template: template).parse).build)
    end

    def self.parse_file(path, template: File.extname(path) == ".in")
      parse(File.binread(path), template: template)
    end
  end
end
