module TwoFactorHelper
  # Public: Draws the authenticator app setup link as an inline SVG QR code. It's built from
  # attributes only (no style attributes or scripts), so the Content Security Policy allows it.
  #
  # user - The User setting up two-factor authentication.
  #
  # Returns the SVG as an ActiveSupport::SafeBuffer.
  def two_factor_qr_code(user)
    svg = RQRCode::QRCode.new(user.provisioning_uri).as_svg(module_size: 4, use_path: true, viewbox: true, standalone: true,
                                                            svg_attributes: { role: "img", "aria-label": "QR code for your authenticator app" })
    svg.sub(/\A<\?xml[^>]*\?>/, "").html_safe # rubocop:disable Rails/OutputSafety
  end

  # Public: Splits the user's two-factor secret into groups of four, for typing into an app by
  # hand.
  #
  # user - The User setting up two-factor authentication.
  #
  # Returns the grouped secret String.
  def two_factor_secret(user) = user.otp_secret.scan(/.{1,4}/).join(" ")
end
