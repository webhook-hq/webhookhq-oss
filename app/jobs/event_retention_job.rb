# Daily: deletes events past each organization's retention (EventRetention).
class EventRetentionJob < ApplicationJob
  queue_as :maintenance

  def perform = EventRetention.run
end
