module CMake
  module AST
    # Explicit distinction between literal text and authored CMake syntax.
    class Argument
      attr_reader :to_source

      def self.literal(value)
        text = String(value)
        raise ArgumentError, "NUL is not valid CMake source" if text.include?("\0")
        escaped = text.gsub(/[\\\"$]/) { |char| "\\" + char }
        new("\"#{escaped}\"")
      end

      def self.word(value)
        text = String(value)
        raise ArgumentError, "not a static CMake word" unless /\A[A-Za-z0-9_.:+\/-]+\z/.match?(text)
        new(text)
      end

      def self.expression(source)
        text = String(source)
        raise ArgumentError, "NUL is not valid CMake source" if text.include?("\0")
        parsed = Parser.new("argument(#{text})").parse
        unless parsed.length == 1 && parsed.first.is_a?(Command) &&
               parsed.first.arguments.length == 1 &&
               parsed.first.arguments.first.raw == text.b &&
               parsed.first.arguments.first.kind != :parenthesis
          raise ArgumentError, "expected one argument expression"
        end
        new(text)
      end

      def initialize(source)
        @to_source = source.b.dup.freeze
        freeze
      end
      private_class_method :new
    end

    module ArgumentEditing
      def replace_argument(command, argument, value)
        assert_member!(command)
        unless command.is_a?(Command) && command.arguments.any? { |a| a.equal?(argument) } &&
               argument.kind != :parenthesis
          raise EditError, "expected an argument belonging to this command"
        end
        spelling = typed_argument(value)
        body = command.body.map { |token| token.equal?(argument) ? spelling : token.to_source }.join
        replace_checked_command(command, body, command.arguments.map { |a| a.equal?(argument) ? spelling : a.raw })
      end

      def append_arguments(command, *values)
        assert_member!(command)
        raise EditError, "expected a command" unless command.is_a?(Command)
        return command if values.empty?
        spellings = values.map { |value| typed_argument(value) }
        body = command.body.map(&:to_source)
        last = command.body.rindex { |token| !token.trivia? }
        index = last ? last + 1 : 0
        body.insert(index, (last ? " " : "") + spellings.join(" "))
        replace_checked_command(command, body.join, command.arguments.map(&:raw) + spellings)
      end

      private

      def replace_checked_command(command, body, expected)
        source = command.prefix + body + command.suffix
        parsed = fragment(source)
        replacement = parsed.grep(Command).first
        unless replacement && replacement.arguments.map(&:raw) == expected
          raise EditError, "edit changes argument boundaries"
        end
        edit_statement(command, parsed)
        replacement
      end

      def typed_argument(value)
        raise ArgumentError, "expected CMake::AST::Argument" unless value.is_a?(Argument)
        value.to_source
      end
    end
  end
end
