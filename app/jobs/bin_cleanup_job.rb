class BinCleanupJob < ApplicationJob
  queue_as :maintenance

  def perform = Bin.delete_expired
end
