module CMake
  module AST
    # Static, intentionally conservative target helpers. CMake is the evaluator.
    module Targets
      def target(name)
        Target.new(self, name)
      end
    end

    class Target
      DECLARATIONS = %w[add_executable add_library].freeze
      SCOPES = %w[PRIVATE PUBLIC INTERFACE].freeze
      SPECIAL = %w[FILE_SET TYPE BASE_DIRS FILES debug optimized general LINK_PRIVATE LINK_PUBLIC LINK_INTERFACE_LIBRARIES].freeze

      attr_reader :name

      def initialize(document, name)
        @document = document
        @name = Argument.word(name).to_source
      end

      def declaration
        candidates = @document.commands.select do |command|
          DECLARATIONS.include?(command.name.downcase) && references?(command)
        end
        unless candidates.length == 1 && top_level?(candidates.first)
          raise EditError, "expected one unconditional top-level declaration for #{name}"
        end
        command = candidates.first
        unless command.arguments.first.raw == name
          raise EditError, "only unquoted static target declarations are supported"
        end
        if command.arguments.drop(1).any? { |arg| %w[ALIAS IMPORTED].include?(arg.raw) }
          raise EditError, "alias or imported target is not editable"
        end
        command
      end

      def sources = ScopedArguments.new(self, "target_sources", "PRIVATE")
      def links = ScopedArguments.new(self, "target_link_libraries", "PRIVATE")
      def compile_features = ScopedArguments.new(self, "target_compile_features", "PRIVATE")

      def add_scoped(command_name, scope, value)
        declared = declaration
        interface_library = declared.name.casecmp?("add_library") &&
                            declared.arguments[1]&.raw == "INTERFACE"
        if interface_library && scope != "INTERFACE"
          raise EditError, "interface library requires INTERFACE scope"
        end
        argument = value.is_a?(Argument) ? value : Argument.literal(value)
        if (SCOPES + SPECIAL).include?(argument.to_source) ||
           (SCOPES + SPECIAL).any? { |word| argument.to_source == Argument.literal(word).to_source }
          raise EditError, "scope or signature keyword cannot be used as a simple value"
        end
        matches = @document.commands(command_name).select { |command| references?(command) }
        if matches.empty?
          # Append after the declaration so the target exists at execution time.
          return @document.append_command(command_name, Argument.word(name), Argument.word(scope), argument)
        end
        unless matches.length == 1 && top_level?(matches.first)
          raise EditError, "ambiguous #{command_name} for #{name}"
        end
        command = matches.first
        unless @document.nodes.index(command) > @document.nodes.index(declared)
          raise EditError, "target command precedes its declaration"
        end
        args = command.arguments
        unless args.first.raw == name && args[1]&.raw == scope &&
               args.drop(2).none? { |arg| (SCOPES + SPECIAL).include?(arg.raw) || arg.kind == :parenthesis }
          raise EditError, "unsupported scope or argument signature for #{command_name}"
        end
        return command if args.drop(2).any? { |arg| arg.raw == argument.to_source }
        @document.append_arguments(command, argument)
      end

      private

      def references?(command)
        raw = command.arguments.first&.raw
        raw == name || raw == Argument.literal(name).to_source
      end

      def top_level?(command)
        @document.nodes.any? { |node| node.equal?(command) }
      end
    end

    class ScopedArguments
      def initialize(target, command, scope)
        @target, @command, @scope = target, command, scope
      end

      def private = self.class.new(@target, @command, "PRIVATE")
      def public = self.class.new(@target, @command, "PUBLIC")
      def interface = self.class.new(@target, @command, "INTERFACE")
      def add(value) = @target.add_scoped(@command, @scope, value)
    end
  end
end
