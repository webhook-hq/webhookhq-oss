# Tells open pages of an endpoint to refresh (Turbo morph), at most once per WINDOW: the first
# event in a window schedules this job, later ones in the same window ride along. A burst of
# webhooks becomes a few refreshes instead of one per event.
class RefreshEndpointJob < ApplicationJob
  queue_as :live
  WINDOW = 0.3.seconds

  def self.schedule(endpoint_id)
    return unless Rails.cache.write("refresh-endpoint/#{endpoint_id}", true, unless_exist: true, expires_in: WINDOW)

    set(wait: WINDOW).perform_later(endpoint_id)
  end

  def self.stream(endpoint_id) = [ "endpoint-events", endpoint_id ]

  def perform(endpoint_id)
    Turbo::StreamsChannel.broadcast_refresh_to(*self.class.stream(endpoint_id))
  end
end
