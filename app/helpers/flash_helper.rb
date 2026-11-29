# Flash messages on app pages (shared/_flash_alerts, shared/_toasts): errors and warnings
# inline at the top of the page until dismissed, notices as a toast that fades.
module FlashHelper
  ALERTS = { alert: "error", error: "error", warning: "warning" }.freeze
  TOASTS = { notice: "success" }.freeze

  # Public: Picks the flash messages shown inline at the top of the page.
  #
  # Returns an Array of [kind, message] pairs, kind being "error" or "warning".
  def flash_alerts = flash_messages(ALERTS)

  # Public: Picks the flash messages shown as toasts under the top bar.
  #
  # Returns an Array of [kind, message] pairs, kind being "success".
  def flash_toasts = flash_messages(TOASTS)

  private

  def flash_messages(kinds)
    kinds.filter_map { |key, kind| [ kind, flash[key] ] if flash[key].present? }
  end
end
