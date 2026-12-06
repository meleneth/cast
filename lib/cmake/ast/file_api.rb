require "json"
require "pathname"
require "fileutils"

module CMake
  module AST
    module FileAPI
      class Error < StandardError; end

      # Stateless query; never invokes CMake or modifies project source.
      def self.request(build_dir)
        query = File.join(build_dir, ".cmake/api/v1/query/codemodel-v2")
        FileUtils.mkdir_p(File.dirname(query))
        File.open(query, "a") {}
        query
      end

      def self.read(build_dir, index: nil)
        Reader.new(build_dir).read(index: index)
      end

      class Reader
        def initialize(build_dir)
          @reply = File.join(File.expand_path(build_dir), ".cmake/api/v1/reply")
        end

        def read(index: nil)
          index ||= Dir.glob(File.join(@reply, "index-*.json")).map { |p| File.basename(p) }.max
          raise Error, "no File API index; request codemodel-v2 and configure first" unless index
          raise Error, "invalid index name" unless /\Aindex-[A-Za-z0-9_.-]+\.json\z/.match?(index)
          data = load_json(index)
          entry = data.fetch("reply").fetch("codemodel-v2")
          raise Error, "CMake did not return codemodel-v2: #{entry['error']}" if entry.key?("error")
          model = load_json(entry.fetch("jsonFile"))
          unless model.fetch("kind") == "codemodel" && model.fetch("version").fetch("major") == 2
            raise Error, "unsupported codemodel version"
          end
          Graph.new(index, model, method(:load_json))
        rescue KeyError, TypeError, NoMethodError, JSON::ParserError, SystemCallError => error
          raise Error, "invalid File API reply: #{error.message}"
        end

        private

        def load_json(name)
          unless name.is_a?(String) && /\A[A-Za-z0-9_.-]+\.json\z/.match?(name)
            raise Error, "unsafe File API reply filename"
          end
          path = File.join(@reply, name)
          unless File.dirname(File.realpath(path)) == File.realpath(@reply)
            raise Error, "reply escapes its directory"
          end
          data = JSON.parse(File.binread(path))
          raise Error, "expected JSON object in #{name}" unless data.is_a?(Hash)
          data
        end
      end

      class Graph
        attr_reader :index, :source_dir, :build_dir, :configurations

        def initialize(index, data, loader)
          @index = index.freeze
          @source_dir = data.fetch("paths").fetch("source").freeze
          @build_dir = data.fetch("paths").fetch("build").freeze
          @configurations = data.fetch("configurations").map { |c| Configuration.new(c, loader) }.freeze
          names = configurations.map(&:name)
          raise Error, "duplicate configuration names" unless names.uniq == names
          freeze
        end

        def configuration(name = nil)
          return configurations.first if name.nil? && configurations.length == 1
          raise Error, "configuration must be specified" if name.nil?
          configurations.find { |c| c.name == name } || raise(Error, "unknown configuration #{name.inspect}")
        end
      end

      class Configuration
        attr_reader :name, :targets

        def initialize(data, loader)
          @name = data.fetch("name").freeze
          @targets = data.fetch("targets").map do |ref|
            Target.new(ref, loader.call(ref.fetch("jsonFile")))
          end.freeze
          ids = targets.map(&:id)
          raise Error, "duplicate target IDs" unless ids.uniq == ids
          freeze
        end

        def target(name)
          matches = targets.select { |t| t.name == name }
          raise Error, "expected exactly one target named #{name.inspect}" unless matches.length == 1
          matches.first
        end

        def target_by_id(id)
          targets.find { |t| t.id == id } || raise(Error, "unresolved target ID #{id.inspect}")
        end

        def dependencies(target)
          raise Error, "foreign target" unless targets.any? { |t| t.equal?(target) }
          target.dependency_ids.map { |id| target_by_id(id) }
        end
      end

      class Target
        attr_reader :id, :name, :type, :sources, :artifacts, :dependency_ids

        def initialize(ref, data)
          @id = ref.fetch("id").freeze
          @name = ref.fetch("name").freeze
          unless data.fetch("id") == id && data.fetch("name") == name
            raise Error, "target reference does not match reply"
          end
          @type = data.fetch("type").freeze
          @sources = paths(data, "sources")
          @artifacts = paths(data, "artifacts")
          @dependency_ids = data.fetch("dependencies", []).map { |d| d.fetch("id").freeze }.freeze
          freeze
        end

        private

        def paths(data, key)
          data.fetch(key, []).map { |entry| entry.fetch("path").freeze }.freeze
        end
      end
    end
  end
end
