module CMake
  module AST
    class EditError < ArgumentError; end

    # Edits operate on complete statement nodes, never on block delimiters.
    # Trivia is independent: removing a statement does not delete its comments.
    module Editing
      def each_statement
        return enum_for(__method__) unless block_given?
        walk_statements(nodes) { |node| yield node }
      end

      def replace(node, source)
        edit_statement(node, fragment(source))
      end

      def remove(node)
        edit_statement(node, [])
        node
      end

      def insert_before(anchor, source)
        additions = fragment(source)
        edit_statement(anchor, additions + [Token.new(:space, "\n"), anchor])
      end

      def insert_after(anchor, source)
        additions = fragment(source)
        edit_statement(anchor, [anchor, Token.new(:space, "\n")] + additions)
      end

      def move_before(node, anchor)
        move_statement(node, anchor, before: true)
      end

      def move_after(node, anchor)
        move_statement(node, anchor, before: false)
      end

      private

      def walk_statements(list, &visitor)
        list.each do |node|
          next unless node.is_a?(Command) || node.is_a?(Block)
          visitor.call(node)
          if node.is_a?(Block)
            node.branches.each { |branch| walk_statements(branch.nodes, &visitor) }
          end
        end
      end

      def fragment(source)
        parsed = Structure.new(Parser.new(source, template: @template).parse).build
        statements = parsed.reject { |node| node.is_a?(Token) && node.trivia? }
        unless statements.length == 1 && (statements.first.is_a?(Command) || statements.first.is_a?(Block))
          raise EditError, "expected exactly one complete statement"
        end
        parsed
      end

      def assert_member!(node)
        unless each_statement.any? { |candidate| candidate.equal?(node) }
          raise EditError, "statement does not belong to this document or is a block delimiter"
        end
      end

      # Persistent path-copy: untouched nodes retain their identity.
      def rewrite(list, target, replacements)
        list.flat_map do |node|
          if node.equal?(target)
            replacements
          elsif node.is_a?(Block)
            branches = node.branches.map do |branch|
              children = rewrite(branch.nodes, target, replacements)
              children == branch.nodes ? branch : Branch.new(branch.header, children)
            end
            [branches == node.branches ? node : Block.new(node.kind, branches, node.closing)]
          else
            [node]
          end
        end
      end

      def edit_statement(node, replacements)
        assert_member!(node)
        commit_edit(rewrite(nodes, node, replacements))
        replacements
      end

      def move_statement(node, anchor, before:)
        assert_member!(node)
        assert_member!(anchor)
        return node if node.equal?(anchor)

        if node.is_a?(Block) && node.branches.any? { |branch|
          found = false
          walk_statements(branch.nodes) { |child| found = true if child.equal?(anchor) }
          found
        }
          raise EditError, "cannot move a block into itself"
        end

        separator = Token.new(:space, "\n")
        # Insert first, then remove the original using a unique temporary marker
        # so moving between branches never depends on shifted array indices.
        marker = Token.new(:space, "")
        without = rewrite(nodes, node, [marker])
        replacement = before ? [node, separator, anchor] : [anchor, separator, node]
        candidate = rewrite(without, anchor, replacement)
        commit_edit(rewrite(candidate, marker, []))
        node
      end

      def commit_edit(candidate)
        # Reparse before publishing, but retain original node identities.
        source = candidate.map(&:to_source).join.b
        parsed = Structure.new(Parser.new(source, template: @template).parse).build
        unless statement_signature(candidate) == statement_signature(parsed)
          raise EditError, "edit changes lexical statement boundaries"
        end
        @nodes = candidate.freeze
      end

      def statement_signature(list)
        list.filter_map do |node|
          case node
          when Command
            [:command, node.to_source]
          when Block
            [:block, node.kind, node.branches.map { |branch|
              [branch.header.to_source, statement_signature(branch.nodes)]
            }, node.closing.to_source]
          when Token
            [:placeholder, node.raw] if node.kind == :placeholder
          end
        end
      end
    end
  end
end
