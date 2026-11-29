# A workspace's home: its endpoints.
class WorkspacesController < ApplicationController
  include WorkspaceScoped

  def show
    @endpoints = current_workspace.endpoints.includes(:organization)
    ids = @endpoints.map(&:id)
    @recent_counts = Event.where(endpoint_id: ids, received_at: 24.hours.ago..).group(:endpoint_id).count
    @last_received = Event.where(endpoint_id: ids).group(:endpoint_id).maximum(:received_at)
  end
end
