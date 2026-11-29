require "rails_helper"

RSpec.describe BrowserCheck do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:check) { described_class.new(out: dir.join("shots"), widths: [ 360 ], schemes: %w[light]) }

  before { skip "Chrome isn't available" unless described_class.available? }

  after { FileUtils.rm_rf(dir) }

  def page(name, body)
    dir.join("#{name}.html").write(<<~HTML)
      <!doctype html><html><head><meta name="viewport" content="width=device-width"><style>body { margin: 0 }</style></head>
      <body>#{body}</body></html>
    HTML
    "file://#{dir.join("#{name}.html")}"
  end

  def shot(name, body) = check.run([ page(name, body) ]).sole

  it "passes a page that fits and runs cleanly, and saves a screenshot" do
    result = shot("clean", "<main><h1>Endpoints</h1><p>Nothing here yet.</p></main>")

    expect([ result.problems, File.size?(result.file).to_i.positive? ]).to eq [ [], true ]
  end

  it "reports sideways scrolling and the element that causes it" do
    result = shot("wide", %(<main><div class="wh-url" style="width: 800px">https://in.webhookhq.dev/acme/stripe</div></main>))

    expect(result.problems).to contain_exactly(a_string_matching(/scrolls sideways by 44[01]px at 360px: div\.wh-url \(right edge 800px\)/))
  end

  it "doesn't count wide content inside its own scroll box" do
    result = shot("scroller", %(<pre style="overflow-x: auto"><code style="display: block; width: 900px">{"id": 1}</code></pre>))

    expect(result.problems).to eq []
  end

  it "reports console errors, uncaught exceptions and failed requests" do
    result = shot("broken", %(<img src="missing.png" alt=""><script>console.error("mount failed"); undefined.call()</script>))

    expect(result.problems.map { |problem| problem[/\A[^:]+: [^:(]+/] }).to contain_exactly(
      "console: mount failed", "console: TypeError", "request failed: file")
  end

  it "reports interactive fields that never render" do
    result = shot("unmounted", %(<div data-controller="turbo-mount-input"></div><div data-controller="turbo-mount-select"><span class="ant-select"></span></div>))

    expect(result.problems).to eq [ "1 interactive field never rendered (turbo-mount)" ]
  end

  it "shoots every width and scheme" do
    results = described_class.new(out: dir.join("shots"), widths: [ 1440, 360 ], schemes: %w[light dark])
      .run([ page("clean", "<p>Hi</p>") ])

    expect(results.map { |result| File.basename(result.file)[/\d+-\w+\.png\z/] }).to eq %w[1440-light.png 1440-dark.png 360-light.png 360-dark.png]
  end
end
