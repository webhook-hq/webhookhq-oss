# One event of an instant bin: the bin page with that event selected (Turbo Frame "event"). It
# opens like the bin's page: with this session's token, else the token form.
class BinEventsController < BinsController
  def show
    super
    @event = @bin.events.find(params[:id])
    render "bins/show"
  end
end
