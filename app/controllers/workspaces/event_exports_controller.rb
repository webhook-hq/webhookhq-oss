# Downloads an endpoint's events as CSV or JSON, with the event list's filters (EventQuery),
# streamed while you wait. Every member.
module Workspaces
  class EventExportsController < ApplicationController
    include WorkspaceScoped

    before_action :load_endpoint

    def show
      audit(format: export_format.upcase)
      scope = EventQuery.new(params.permit(*EventQuery::FILTERS).to_h).apply(@endpoint.events)
      stream_download(EventExport.new(scope).public_send(export_format), "#{@endpoint.slug}-events-#{Time.current.utc.strftime("%Y%m%d-%H%M")}.#{export_format}")
    end

    private

    def load_endpoint = @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug])

    def export_format = params[:format] == "json" ? "json" : "csv"

    def stream_download(body, filename)
      headers["Content-Type"] = filename.end_with?(".json") ? "application/json" : "text/csv; charset=utf-8"
      headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(disposition: "attachment", filename:)
      headers["Cache-Control"] = "no-store"
      headers["X-Accel-Buffering"] = "no"
      headers.delete("Content-Length")
      self.response_body = body
    end
  end
end
