require "spec_helper"
require "tmpdir"

RSpec.describe CMake::AST::FileAPI do
  around do |example|
    Dir.mktmpdir do |dir|
      @build = dir
      @reply = File.join(dir, ".cmake/api/v1/reply")
      FileUtils.mkdir_p(@reply)
      example.run
    end
  end

  def json(name, data)
    File.write(File.join(@reply, name), JSON.generate(data))
  end

  def fixture
    json("index-2026.json", {"reply"=>{"codemodel-v2"=>{"jsonFile"=>"model.json"}}})
    json("model.json", {"kind"=>"codemodel","version"=>{"major"=>2,"minor"=>8},
      "paths"=>{"source"=>"/source","build"=>@build},
      "configurations"=>[{"name"=>"Debug","targets"=>[
        {"id"=>"app::1","name"=>"app","jsonFile"=>"app.json"},
        {"id"=>"core::2","name"=>"core","jsonFile"=>"core.json"}]}]})
    json("app.json", {"id"=>"app::1","name"=>"app","type"=>"EXECUTABLE",
      "sources"=>[{"path"=>"src/main.cpp"}],"dependencies"=>[{"id"=>"core::2"}]})
    json("core.json", {"id"=>"core::2","name"=>"core","type"=>"STATIC_LIBRARY"})
  end

  it "writes an idempotent stateless query without executing CMake" do
    path = described_class.request(@build)
    expect(File.basename(path)).to eq("codemodel-v2")
    expect(File.size(path)).to eq(0)
    expect(described_class.request(@build)).to eq(path)
  end

  it "reads configured targets and resolves dependencies by ID" do
    fixture
    graph = described_class.read(@build)
    config = graph.configuration
    app = config.target("app")
    expect(app.type).to eq("EXECUTABLE")
    expect(app.sources).to eq(["src/main.cpp"])
    expect(config.dependencies(app).map(&:name)).to eq(["core"])
    expect(graph.configurations.map(&:name)).to eq(["Debug"])
  end

  it "fails explicitly on missing index or missing configuration" do
    expect { described_class.read(@build) }.to raise_error(described_class::Error)
    fixture
    expect { described_class.read(@build).configuration("Release") }.to raise_error(described_class::Error)
  end

  it "rejects traversal through referenced reply filenames" do
    fixture
    json("index-2026.json", {"reply"=>{"codemodel-v2"=>{"jsonFile"=>"../model.json"}}})
    expect { described_class.read(@build) }.to raise_error(described_class::Error, /unsafe/)
  end
end
