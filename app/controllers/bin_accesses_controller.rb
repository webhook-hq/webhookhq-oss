# Opening an instant bin with its token, from the form a browser without it gets
# (bins/access): the right token is remembered in the session (RememberedBins) and opens the bin.
# A wrong token and a bin that doesn't exist get the same answer; only someone with the token
# learns that a bin expired. Rate limited per IP address, like making bins.
class BinAccessesController < ApplicationController
  include RememberedBins

  skip_before_action :authenticate_user!
  layout "public"

  rate_limit to: 10, within: 10.minutes, only: :create, by: -> { request.remote_ip }, store: RateLimitStore, with: -> { too_many_tries }

  def create
    no_store
    slug, token = params[:bin_slug], params[:token].to_s.strip
    bin = Bin.find(slug, token)
    return refuse(slug) unless bin
    return render("bins/expired", status: :gone) if bin.expired?

    @endpoint = bin
    remember_bin(slug, token)
    redirect_to bin_url(slug), status: :see_other
  end

  private

  def refuse(slug)
    bin_id = Bin.organization.endpoints.where(slug:).pick(:id)
    logger.info(WhqLog.line("Bin token refused", reason: bin_id ? "wrong_token" : "unknown_bin", endpoint_id: bin_id, outcome: "failed"))
    flash.now[:alert] = "That token doesn't match. Check it and try again."
    render "bins/access", locals: { slug: }, status: :unprocessable_content
  end

  def too_many_tries
    logger.warn(WhqLog.line("Bin token tries rate limited", reason: "rate_limited", outcome: "failed"))
    flash.now[:alert] = "Too many tries. Wait a few minutes, then try again."
    render "bins/access", locals: { slug: params[:bin_slug] }, status: :too_many_requests
  end
end
