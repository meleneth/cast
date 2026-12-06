module CMake
  module AST
    class Document
      attr_reader :nodes

      def initialize(nodes = [])
        @nodes = nodes.dup.freeze
      end

      def commands(name = nil)
        nodes.grep(Command).select { |command| name.nil? || command.name.casecmp?(name.to_s) }
      end

      def to_source = nodes.map(&:to_source).join.b

      def write(path)
        File.binwrite(path, to_source)
      end

      # Raw argument spellings are explicitly syntax, not evaluated values.
      def append_command(name, *raw_arguments)
        spelling = "#{name}(#{raw_arguments.join(' ')})"
        parsed = Parser.new(spelling).parse
        unless parsed.length == 1 && parsed.first.is_a?(Command) &&
               parsed.first.name == name.to_s &&
               parsed.first.arguments.map(&:raw) == raw_arguments.map(&:b)
          raise ArgumentError, "expected a command and individual raw argument spellings"
        end
        separator = nodes.empty? || to_source.end_with?("\n") ? [] : [Token.new(:space, "\n")]
        @nodes = (nodes + separator + parsed + [Token.new(:space, "\n")]).freeze
        parsed.first
      end
    end
  end
end
