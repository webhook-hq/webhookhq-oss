module Forwarding
  # Creates a delivery (and its queue row) for each event and each of its endpoint's
  # destinations. Called by EventProcessor in its batch transaction, so a processed event always
  # has its deliveries. A paused destination's deliveries wait (next_attempt_at NULL).
  module Enqueue
    module_function

    def call(events)
      destinations = Destination.where(endpoint_id: events.map(&:endpoint_id).uniq)
                                .pluck(:id, :endpoint_id, :paused_at).group_by { |_, endpoint_id, _| endpoint_id }
      return if destinations.empty?

      deliveries, queue = [], []
      now = Time.current
      events.each do |event|
        destinations.fetch(event.endpoint_id, []).each do |destination_id, _, paused_at|
          id = SecureRandom.uuid
          due = paused_at ? nil : now
          deliveries << { id:, received_at: event.received_at, event_id: event.id, destination_id:, endpoint_id: event.endpoint_id,
                          workspace_id: event.workspace_id, organization_id: event.organization_id, next_attempt_at: due, state: "pending" }
          queue << { delivery_id: id, received_at: event.received_at, event_id: event.id, destination_id:,
                     retries_left: Schedule.initial_retries, next_attempt_at: due }
        end
      end
      return if deliveries.empty?

      Delivery.insert_all!(deliveries)
      DeliveryQueue.insert_all!(queue)
    end
  end
end
