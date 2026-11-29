require "rails_helper"

RSpec.describe WhqLog do
  describe ".line" do
    it "puts key=value pairs after the message, leaving out nil values" do
      expect(described_class.line("Delivery failed", event_id: "8c1e", status: 503, retry_at: nil)).to eq("Delivery failed event_id=8c1e status=503")
    end

    it "quotes values that would break the line" do
      expect(described_class.line("Refused", reason: "a b=c")).to eq('Refused reason="a b=c"')
    end

    it "escapes control characters in the message and values, so a line can't end early or forge another" do
      line = described_class.line("Created x\n[AUDIT] forged", slug: "a\e[31mb\u0000")

      expect(line).to eq('Created x\\n[AUDIT] forged slug="a\\e[31mb\\u0000"').and(satisfy { |text| !text.match?(/[[:cntrl:]]/) })
    end
  end

  describe ".work" do
    it "runs under a new request id, tagged and set as Current.request_id" do
      lines = capture_log { described_class.work { |id| Rails.logger.info("Batch #{Current.request_id == id}") } }

      expect(lines.sole).to match(/\A\[\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\] Batch true\z/)
    end
  end

  describe WhqLog::Formatter do
    # Writes with a logger using this formatter for the "web" process, and returns the output.
    def written
      output = StringIO.new
      yield ActiveSupport::Logger.new(output).tap { |logger| logger.formatter = described_class.new("web") }
      output.string
    end

    it "starts every line with the process, before the tags" do
      output = StringIO.new
      logger = ActiveSupport::TaggedLogging.new(ActiveSupport::Logger.new(output).tap { |l| l.formatter = described_class.new("deliveries") })
      logger.tagged("8c1e") { logger.info("Delivery succeeded") }

      expect(output.string).to eq("[deliveries] [8c1e] Delivery succeeded\n")
    end

    it "says the level of warnings and errors, and leaves info lines as Rails writes them" do
      output = written { |logger| [ %i[info Accepted], %i[warn Retrying], %i[error Failed] ].each { |level, text| logger.public_send(level, text) } }

      expect(output).to eq("[web] Accepted\n[web] WARN Retrying\n[web] ERROR Failed\n")
    end

    it "tags a job's lines [jobs], even when the job runs inside the web process" do
      output = written do |logger|
        WhqLog.work("8c1e", process: "jobs") { logger.info("Performing") }
        logger.info("Started")
      end

      expect(output).to eq("[jobs] Performing\n[web] Started\n")
    end
  end

  it "names the process from the program that started it" do
    expect(%w[bin/jobs bin/events bin/deliveries bin/rails].map { |program| described_class.process_for(program) })
      .to eq(%w[jobs events deliveries web])
  end
end
