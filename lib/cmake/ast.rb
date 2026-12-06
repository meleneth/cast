require_relative "ast/version"
require_relative "ast/syntax"
require_relative "ast/parser"
require_relative "ast/editing"
require_relative "ast/arguments"
require_relative "ast/targets"
require_relative "ast/file_api"
require_relative "ast/verification"
require_relative "ast/document"
require_relative "ast/structure"

module CMake
  module AST
    def self.parse(source, template: false)
      Document.new(Structure.new(Parser.new(source, template: template).parse).build, template: template)
    end

    def self.parse_file(path, template: File.extname(path) == ".in")
      parse(File.binread(path), template: template)
    end
  end
end
