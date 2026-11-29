# The instant bins this browser may open: the session holds the tokens of the last REMEMBERED
# bins it made or opened with their token, newest first, as [slug, token] pairs. That's the only
# place a bin's token is kept outside the person's own notes; it never goes in a URL.
module RememberedBins
  REMEMBERED = 5

  private

  # Internal: Keeps a bin's token in the session, newest first, dropping the oldest past
  # REMEMBERED.
  #
  # slug  - The bin's slug String.
  # token - The raw token String.
  #
  # Returns nothing.
  def remember_bin(slug, token)
    session[:bins] = ([ [ slug, token ] ] + Array(session[:bins]).reject { |known, _| known == slug }).first(REMEMBERED)
    nil
  end

  def remembered_bin_token(slug) = Array(session[:bins]).find { |known, _| known == slug }&.last

  # Internal: Finds the bins the session remembers that still open and haven't expired.
  #
  # Returns an Array of Endpoints, newest first.
  def remembered_bins
    Array(session[:bins]).filter_map do |slug, token|
      bin = Bin.find(slug, token)
      bin if bin && !bin.expired?
    end
  end
end
