# Shows a consent's words (ConsentWording) as a checkbox label, with the documents they name
# linked, without changing a character of the text Consent stores.
module ConsentHelper
  # Public: Renders consent words with "Terms of Service" and "Privacy Policy" linked to the
  # operator's documents (Consent.documents), opening in a new tab, so a ticked box stays ticked.
  #
  # text - The String words, from ConsentWording.
  #
  # Returns an HTML-safe String.
  def consent_text(text)
    documents = Consent.documents
    pattern = Regexp.union(ConsentWording::LINKS.keys)
    safe_join(text.split(/(#{pattern})/).map do |part|
      url = documents[ConsentWording::LINKS[part]]
      url ? link_to(part, url, target: "_blank", rel: "noopener") : part
    end)
  end
end
