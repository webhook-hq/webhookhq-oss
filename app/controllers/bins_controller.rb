# Instant bins (Bin) for anyone, no account needed: /bins/new offers one, POST /bins makes it,
# and /bins/<slug> shows what it received, live. A bin's token is its only key and never goes in
# a URL: it's shown once, on the bin's page right after it's made, and this browser's session
# remembers it (RememberedBins). A browser without it gets the token form (BinAccessesController),
# which looks the same whether or not the bin exists.
class BinsController < ApplicationController
  include RememberedBins

  skip_before_action :authenticate_user!
  layout "public"
  before_action :set_bin, only: :show
  rate_limit to: 10, within: 1.hour, only: :create, by: -> { request.remote_ip }, store: Rails.cache,
             with: -> { redirect_to new_bin_url, alert: "That's a lot of bins. Try again in an hour, or sign up for endpoints that last." }

  LIST_COLUMNS = Workspaces::EndpointsController::LIST_COLUMNS

  def new
    @recent = remembered_bins
  end

  def create
    bin, token = Bin.create!
    remember_bin(bin.slug, token)
    flash[:new_bin] = bin.slug # the next page shows the token, once
    redirect_to bin_url(bin), status: :see_other
  end

  def show
    @events = @bin.events.select(*LIST_COLUMNS).limit(Bin::DAILY_LIMIT).to_a
    @event = @events.first && @bin.events.find(@events.first.id)
  end

  private

  def set_bin
    no_store
    slug = params[:bin_slug] || params[:slug]
    @bin = Bin.find(slug, remembered_bin_token(slug))
    return render("bins/access", locals: { slug: }) unless @bin
    return render("bins/expired", status: :gone) if @bin.expired?

    @endpoint = @bin
    @new_token = remembered_bin_token(slug) if flash[:new_bin] == slug
  end
end
