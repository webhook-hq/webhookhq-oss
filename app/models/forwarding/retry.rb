module Forwarding
  # Sends a delivery that failed or was cancelled once more, now, without further automatic
  # retries. Returns false if it's still pending (already queued) or its destination is gone.
  module Retry
    module_function

    def call(delivery)
      return false if delivery.pending? || delivery.destination.nil?

      Delivery.transaction do
        Delivery.where(id: delivery.id, received_at: delivery.received_at) # received_at: only its partition
                .update_all(state: "pending", next_attempt_at: Time.current, completed_at: nil, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        DeliveryQueue.create!(delivery_id: delivery.id, received_at: delivery.received_at, event_id: delivery.event_id,
                              destination_id: delivery.destination_id, retries_left: 0, next_attempt_at: Time.current)
      end
      true
    end
  end
end
