class TunnelCleanupJob < ApplicationJob
  queue_as :maintenance

  def perform = Tunnel.close_stale!
end
