# Keeps the coming week's event partitions in place (EventPartitions). Runs hourly, so a fresh
# database or a missed run is fixed within the hour.
class EventPartitionsJob < ApplicationJob
  queue_as :maintenance

  def perform = EventPartitions.ensure!
end
