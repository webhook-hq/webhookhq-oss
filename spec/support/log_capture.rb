# Captures the lines the test log gets during a block at info and above, the levels production
# logs, as written, tags included ("[<request id>] Webhook accepted ..."). Reads them from the
# logger's own formatter, so tags pushed by Rails (config.log_tags, Active Job) and by
# WhqLog.work show as they would in production.
#
#   lines = capture_log { post "/acme/stripe" }
#   lines = capture_log(levels: true) { post "/acme/stripe" }  # => ["INFO [<request id>] Webhook accepted ..."]
module LogCapture
  def capture_log(levels: false)
    lines = []
    formatter = Rails.logger.broadcasts.first.formatter
    allow(formatter).to receive(:call).and_wrap_original do |call, *args|
      call.(*args).tap { |line| lines << (levels ? "#{args.first} #{line.chomp}" : line.chomp) unless args.first == "DEBUG" }
    end
    yield
    lines
  end
end

RSpec.configure { |config| config.include LogCapture }
