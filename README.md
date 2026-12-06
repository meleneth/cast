# CMake::AST (Cast)

Ruby library for lossless CMake syntax parsing, construction and structural transformation. CMake remains the evaluator.

## Development

Ruby 3.2+, Bundler. Run `bundle install` and `bundle exec rake`. GitLab CI only. A Debian-based Dockerfile is available.

```ruby
require "cmake/ast"
document = CMake::AST.parse_file("CMakeLists.txt")
document.commands(:add_library)
document.to_source

generated = CMake::AST::Document.new
generated.append_command(:project, "example", "LANGUAGES", "CXX")
generated.write("CMakeLists.txt")
```

CLI: `cmake-ast check FILE` or `cmake-ast roundtrip FILE`.

## Initial scope

The first parser is a dependency-free Ruby scanner, not a complete CMake grammar. It preserves whitespace, line/bracket comments, bracket/quoted/unquoted arguments and nested parentheses within commands. Control-flow commands are grouped into nested blocks with explicit branch nodes; legacy embedded quotes, full lexical validation, semantic graph analysis and CMake File API verification are follow-up work. Construction accepts raw argument spellings, not arbitrary escaped values. Offsets refer to original source bytes; constructed nodes have synthetic-document offsets. No evaluation of variables or generator expressions is attempted.

The Tree-sitter integration remains an evaluation task; no dependency on an unverified grammar binding is introduced.

## Regression corpus

33 files across eight projects, including nested builds, package templates and the vendored MIT-licensed CPM module (license retained in source). Package templates use explicit `template: true` parsing, automatically selected by `parse_file` for `.in` files. Standalone substitution placeholders are preserved as syntax tokens, never expanded. Fixtures are checked against original Git blob IDs.

`document.nodes` exposes nested `Block` and `Branch` nodes, preserving every delimiter and trivia byte. `document.commands` still returns commands in original source order, including block headers and closers. `append_block(source)` appends a complete validated block; `append_command` rejects control delimiters. Grouping is syntactic, not conditional evaluation.

## Structural edits

`each_statement` walks complete commands and blocks (not control delimiters). `replace(node, source)`, `remove(node)`, `insert_before(anchor, source)`, `insert_after(anchor, source)`, `move_before(node, anchor)` and `move_after(node, anchor)` operate on node identity, including nested branches. Replacements are parsed before mutation; the candidate document is reparsed and checked for changed statement boundaries. Unrelated nodes retain identity; changed ancestor blocks are rebuilt. Trivia is not automatically attached to statements; inserted separators use LF. Offsets are original parse offsets, not live positions after edits. No semantic equivalence is implied when moving between scopes.
