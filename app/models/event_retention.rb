# Deletes events and their deliveries once they're older than the instance's retention
# (WHQ_RETENTION_DAYS, default 30 days), so data is removed, not hidden, and erasure holds.
# - Whole days past the retention are dropped as partitions (instant).
# - What's left before the cutoff (part of a day, rows in the default partition) is deleted in
#   batches.
module EventRetention
  BATCH_SIZE = 5_000
  MODELS = [ Event, Delivery ].freeze # both partitioned by day on the event's received_at

  module_function

  # Public: Tells how long events are kept (config.x.retention_days, from WHQ_RETENTION_DAYS).
  #
  # Returns the Integer number of days.
  def days = Rails.configuration.x.retention_days

  def run(now: Time.current)
    cutoff = now - days.days
    drop_expired_partitions(cutoff)
    MODELS.each { |model| delete_in_batches(model.where(received_at: ...cutoff)) }
    AuditVersion.where(created_at: ...(now - AuditVersion::RETENTION)).delete_all
  end

  # Public: Drops the partitions of whole days before the cutoff.
  #
  # cutoff - The Time before which nothing is kept.
  #
  # Returns nothing.
  def drop_expired_partitions(cutoff)
    EventPartitions.before(cutoff.utc.to_date).each do |day|
      EventPartitions.drop(day)
    end
  end

  # Public: Deletes a scope's rows BATCH_SIZE at a time. The outer delete keeps the scope's own
  # conditions (received_at), so Postgres only touches partitions in that time range.
  #
  # scope - The ActiveRecord::Relation of Events or Deliveries to delete.
  #
  # Returns nothing.
  def delete_in_batches(scope)
    loop { break if scope.where(id: scope.limit(BATCH_SIZE).select(:id)).delete_all < BATCH_SIZE }
  end
end
