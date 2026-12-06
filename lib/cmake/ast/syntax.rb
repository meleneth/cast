module CMake
  module AST
    class ParseError < StandardError
      attr_reader :offset

      def initialize(message, offset)
        @offset = offset
        super("#{message} at byte #{offset}")
      end
    end

    class Token
      attr_reader :kind, :raw, :offset

      def initialize(kind, raw, offset: nil)
        @kind = kind
        @raw = raw.b.dup.freeze
        @offset = offset
        freeze
      end

      def to_source = raw
      def trivia? = %i[space comment].include?(kind)
    end

    class Command
      attr_reader :name, :prefix, :body, :suffix, :offset

      def initialize(name:, prefix:, body:, suffix:, offset: nil)
        @offset = offset
        @name = name.dup.freeze
        @prefix = prefix.b.dup.freeze
        @body = body.dup.freeze
        @suffix = suffix.b.dup.freeze
        freeze
      end

      def arguments = body.reject(&:trivia?)
      def to_source = prefix + body.map(&:to_source).join + suffix
    end
  end
end
