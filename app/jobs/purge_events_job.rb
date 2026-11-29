# Deletes the events and deliveries of a deleted endpoint, workspace or organization, in batches
# so a large delete never holds long locks. Both tables are partitioned and have no foreign
# keys, so this is what makes deleting customer data actually remove it.
class PurgeEventsJob < ApplicationJob
  queue_as :maintenance

  BATCH_SIZE = 5_000
  SCOPES = %w[endpoint_id workspace_id organization_id].freeze

  def perform(column, id)
    raise ArgumentError, "can't purge events by #{column}" unless SCOPES.include?(column)

    loop { break if Event.where(column => id).limit(BATCH_SIZE).delete_all < BATCH_SIZE }
    loop { break if Delivery.where(column => id).limit(BATCH_SIZE).delete_all < BATCH_SIZE }
  end
end
