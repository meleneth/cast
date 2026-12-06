module CMake
  module AST
    module Verification
      class Error < StandardError; end

      # Explicit expected facts, not inferred claims about unevaluated source.
      class Expectations
        def initialize
          @targets = {}
        end

        def target(name, type: nil, sources: [], dependencies: [])
          raise ArgumentError, "duplicate target expectation #{name}" if @targets.key?(name)
          @targets[name] = {
            type: type,
            sources: sources.map(&:to_s).freeze,
            dependencies: dependencies.map(&:to_s).freeze
          }.freeze
          self
        end

        def verify(graph, configuration: nil)
          config = graph.configuration(configuration)
          errors = []
          @targets.each do |name, expected|
            begin
              target = config.target(name)
            rescue FileAPI::Error => error
              errors << error.message
              next
            end
            if expected[:type] && target.type != expected[:type]
              errors << "#{name}: expected type #{expected[:type]}, got #{target.type}"
            end
            (expected[:sources] - target.sources).each do |source|
              errors << "#{name}: missing source #{source}"
            end
            begin
              actual = config.dependencies(target).map(&:name)
              (expected[:dependencies] - actual).each do |dependency|
                errors << "#{name}: missing dependency #{dependency}"
              end
            rescue FileAPI::Error => error
              errors << "#{name}: #{error.message}"
            end
          end
          Result.new(config.name, errors)
        end
      end

      class Result
        attr_reader :configuration, :errors

        def initialize(configuration, errors)
          @configuration = configuration
          @errors = errors.map(&:freeze).freeze
          freeze
        end

        def success? = errors.empty?

        def verify!
          raise Error, errors.join("\n") unless success?
          self
        end
      end
    end
  end
end
