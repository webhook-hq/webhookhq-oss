# Deliveries still to be sent (see Delivery and Forwarding::Dispatcher).
class DeliveryQueue < ApplicationRecord
  self.table_name = "delivery_queue"
  self.primary_key = :delivery_id

  belongs_to :destination
end
