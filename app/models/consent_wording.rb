# The words of the sign-up consent checkbox, in one place: the pages render them and Consent
# stores them, so what a person saw and what was recorded can't drift. They name the privacy
# policy only when the operator set WHQ_PRIVACY_URL (Consent.documents).
#
#   ConsentWording.sign_up_terms
#   # => "I agree to the Terms of Service and Privacy Policy."
module ConsentWording
  # The phrases linked to their documents wherever the words are shown (ConsentHelper).
  LINKS = { "Terms of Service" => "terms", "Privacy Policy" => "privacy" }.freeze

  module_function

  # Public: Gives the sign-up checkbox's words.
  #
  # Returns the String.
  def sign_up_terms = "I agree to the #{documents_named}."

  # Public: Gives the message shown when the box wasn't ticked.
  #
  # Returns the String.
  def sign_up_refusal = "Agree to the #{documents_named} to create an account."

  def documents_named = Consent.documents.key?("privacy") ? "Terms of Service and Privacy Policy" : "Terms of Service"
  private_class_method :documents_named
end
