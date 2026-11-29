# The CLI's side of a tunnel (`whq listen`). Subscribing with a tunnel the connection's access
# token opened streams that tunnel's webhooks (TunnelDelivery). The CLI answers with `result`
# for each one and a `heartbeat` every Tunnel::HEARTBEAT; unsubscribing (or going quiet) closes it.
class TunnelChannel < ApplicationCable::Channel
  def subscribed
    @tunnel = access_token && Tunnel.where(disconnected_at: nil, access_token:).find_by(id: params[:tunnel_id])
    return reject unless @tunnel&.authorized?

    stream_from @tunnel.stream
    @tunnel.seen!
  end

  def unsubscribed = @tunnel&.disconnect!

  # Public: Keeps the tunnel open, or closes it when its token has lost access to the endpoint
  # (Tunnel#authorized?), so a removed member stops receiving its webhooks within one heartbeat.
  #
  # Returns nothing.
  def heartbeat(_data)
    @tunnel.reload
    if !@tunnel.disconnected_at && !@tunnel.authorized?
      @tunnel.disconnect!
      return transmit({ type: "closed", reason: "You no longer have access to this endpoint, or your access token expired." })
    end

    @tunnel.disconnected_at ? transmit({ type: "closed", reason: "This tunnel was closed. Run whq listen again." }) : @tunnel.seen!
  end

  def result(data) = TunnelDelivery.record_result(@tunnel, data)
end
