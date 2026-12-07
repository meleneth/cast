module CMake
  module AST
    class Document
      include Editing
      include ArgumentEditing
      include Targets
      attr_reader :nodes

      def initialize(nodes = [], template: false)
        @template = template
        @nodes = nodes.dup.freeze
      end

      def commands(name = nil)
        each_command.select { |command| name.nil? || command.name.casecmp?(name.to_s) }
      end

      def each_command
        return enum_for(__method__) unless block_given?
        nodes.each do |node|
          if node.is_a?(Command)
            yield node
          elsif node.is_a?(Block)
            node.each_command { |command| yield command }
          end
        end
      end

      def to_source = nodes.map(&:to_source).join.b

      def write(path)
        File.binwrite(path, to_source)
      end

      # Parse a complete block before appending it; no partial mutation on failure.
      def append_block(source)
        parsed = Structure.new(Parser.new(source).parse).build
        blocks = parsed.reject { |node| node.is_a?(Token) && node.trivia? }
        unless blocks.length == 1 && blocks.first.is_a?(Block)
          raise ArgumentError, "expected one complete control-flow block"
        end
        separator = nodes.empty? || to_source.end_with?("\n") ? [] : [Token.new(:space, "\n")]
        ending = source.end_with?("\n") ? [] : [Token.new(:space, "\n")]
        @nodes = (nodes + separator + parsed + ending).freeze
        blocks.first
      end

      # Raw argument spellings are explicitly syntax, not evaluated values.
      def append_command(name, *raw_arguments, lines: [], blank_before: false)
        spellings = ->(arguments) { arguments.map { |arg| arg.is_a?(Argument) ? arg.to_source : arg } }
        inline = spellings.call(raw_arguments)
        rows = lines.map { |line| spellings.call(line) }
        body = inline.join(" ")
        rows.each { |row| body += "\n  #{row.join(' ')}" }
        body += "\n" unless rows.empty?
        parsed = Parser.new("#{name}(#{body})").parse
        if Structure.control_command?(name.to_s)
          raise ArgumentError, "use append_block for structured control flow"
        end
        unless parsed.length == 1 && parsed.first.is_a?(Command) &&
               parsed.first.name == name.to_s &&
               parsed.first.arguments.map(&:raw) == (inline + rows.flatten(1)).map(&:b)
          raise ArgumentError, "expected a command and individual raw argument spellings"
        end
        separator = []
        unless nodes.empty?
          trailing = nodes.last.to_source
          spacing = trailing.end_with?("\n") ? "" : "\n"
          spacing += "\n" if blank_before && !trailing.end_with?("\n\n")
          separator << Token.new(:space, spacing) unless spacing.empty?
        end
        @nodes = (nodes + separator + parsed + [Token.new(:space, "\n")]).freeze
        parsed.first
      end
    end
  end
end
