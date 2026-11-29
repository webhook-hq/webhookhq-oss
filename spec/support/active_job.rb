# Run jobs (including Devise's emails, sent with deliver_later) inline in specs.
RSpec.configure do |config|
  config.include ActiveJob::TestHelper
  config.around(:each, :perform_jobs) { |example| perform_enqueued_jobs { example.run } }
end
