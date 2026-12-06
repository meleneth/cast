module CMake
  module AST
    # Each branch owns the exact trivia and nodes after its header.
    class Branch
      attr_reader :header, :nodes

      def initialize(header, nodes)
        @header = header
        @nodes = nodes.dup.freeze
        freeze
      end

      def to_source = header.to_source + nodes.map(&:to_source).join

      def each_command
        return enum_for(__method__) unless block_given?
        yield header
        nodes.each do |node|
          if node.is_a?(Command)
            yield node
          elsif node.is_a?(Block)
            node.each_command { |command| yield command }
          end
        end
      end
    end

    class Block
      attr_reader :kind, :branches, :closing

      def initialize(kind, branches, closing)
        @kind = kind
        @branches = branches.dup.freeze
        @closing = closing
        freeze
      end

      def opening = branches.first.header
      def offset = opening.offset
      def to_source = branches.map(&:to_source).join + closing.to_source

      def each_command
        return enum_for(__method__) unless block_given?
        branches.each { |branch| branch.each_command { |command| yield command } }
        yield closing
      end
    end

    # Syntax-only grouping. Never evaluates conditions or executes commands.
    class Structure
      PAIRS = %w[if foreach while function macro block].to_h { |name| [name, "end#{name}"] }.freeze
      BRANCHES = %w[elseif else].freeze
      Frame = Struct.new(:kind, :header, :nodes, :branches, :seen_else, keyword_init: true)

      def self.control_command?(name)
        name = name.downcase
        PAIRS.key?(name) || PAIRS.value?(name) || BRANCHES.include?(name)
      end

      def initialize(nodes)
        @nodes = nodes
      end

      def build
        root = []
        stack = []
        @nodes.each do |node|
          current = stack.empty? ? root : stack.last.nodes
          name = node.is_a?(Command) ? node.name.downcase : nil
          if PAIRS.key?(name)
            stack.push(Frame.new(kind: name, header: node, nodes: [], branches: [], seen_else: false))
          elsif BRANCHES.include?(name)
            frame = stack.last
            unless frame && frame.kind == "if" && !frame.seen_else
              raise ParseError.new("unexpected #{name}", node.offset)
            end
            frame.branches << Branch.new(frame.header, frame.nodes)
            frame.header = node
            frame.nodes = []
            frame.seen_else = name == "else"
          elsif PAIRS.value?(name)
            frame = stack.last
            unless frame && PAIRS.fetch(frame.kind) == name
              raise ParseError.new("unexpected #{name}", node.offset)
            end
            stack.pop
            frame.branches << Branch.new(frame.header, frame.nodes)
            target = stack.empty? ? root : stack.last.nodes
            target << Block.new(frame.kind.to_sym, frame.branches, node)
          else
            current << node
          end
        end
        unless stack.empty?
          frame = stack.last
          raise ParseError.new("unterminated #{frame.kind} block", frame.header.offset)
        end
        root
      end
    end
  end
end
