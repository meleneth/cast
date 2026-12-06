require "strscan"

module CMake
  module AST
    # Initial syntax subset. Does not evaluate variables or generator expressions.
    class Parser
      def initialize(source, template: false)
        @template = template
        @scan = StringScanner.new(source.b)
      end

      def parse
        nodes = []
        until @scan.eos?
          nodes << (trivia || placeholder || command)
        end
        nodes
      end

      private

      def fail_at(message, offset = @scan.pos)
        raise ParseError.new(message, offset)
      end

      def token(kind, raw, offset)
        Token.new(kind, raw, offset: offset)
      end

      def bracket(kind)
        start = @scan.pos
        opener = @scan.scan(kind == :comment ? /#\[=*\[/ : /\[=*\[/)
        return unless opener

        ending = "]" + ("=" * opener.count("=")) + "]"
        rest = @scan.scan_until(Regexp.new(Regexp.escape(ending)))
        fail_at("unterminated bracket #{kind}", start) unless rest
        token(kind, opener + rest, start)
      end

      def trivia
        start = @scan.pos
        if (raw = @scan.scan(/[ \t\r\n]+/))
          token(:space, raw, start)
        elsif @scan.peek(1) == "#"
          bracket(:comment) || token(:comment, @scan.scan(/#[^\r\n]*/), start)
        end
      end

      def placeholder
        return unless @template
        start = @scan.pos
        raw = @scan.scan(/@[A-Za-z_][A-Za-z_0-9]*@/)
        token(:placeholder, raw, start) if raw
      end

      def command
        start = @scan.pos
        name = @scan.scan(/[A-Za-z_][A-Za-z_0-9]*/)
        fail_at("expected command", start) unless name
        @scan.skip(/[ \t]*/)
        fail_at("expected opening parenthesis") unless @scan.scan(/\(/)
        prefix = @scan.string.byteslice(start...@scan.pos)
        body = []
        depth = 0
        until @scan.eos?
          if (item = trivia)
            body << item
          elsif @scan.peek(1) == ")" && depth.zero?
            return Command.new(name: name, prefix: prefix, body: body, suffix: @scan.get_byte, offset: start)
          elsif (raw = @scan.scan(/[()]/))
            depth += raw == "(" ? 1 : -1
            body << token(:parenthesis, raw, @scan.pos - 1)
          else
            body << argument
          end
        end
        fail_at("unterminated command", start)
      end

      def argument
        start = @scan.pos
        item = bracket(:bracket)
        return item if item
        if @scan.peek(1) == '"'
          @scan.get_byte
          until @scan.eos?
            if @scan.scan(/\\/)
              fail_at("unterminated escape") unless @scan.get_byte
            elsif @scan.scan(/"/)
              return token(:quoted, @scan.string.byteslice(start...@scan.pos), start)
            else
              @scan.get_byte
            end
          end
          fail_at("unterminated quoted argument", start)
        end

        raw = @scan.scan(/(?:\\[\s\S]|[^ \t\r\n()#"\\])+/)
        fail_at("unsupported argument syntax", start) unless raw
        token(:unquoted, raw, start)
      end
    end
  end
end
