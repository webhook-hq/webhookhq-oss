# Daily event partitions aren't in db/structure.sql (they're created at runtime), so create the
# current ones once per run; transactional specs then never leave rows in events_default.
RSpec.configure do |config|
  config.before(:suite) { EventPartitions.ensure! }
end
