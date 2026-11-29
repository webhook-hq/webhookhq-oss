# Applies a visitor's saved light/dark choice before the first paint, so the page never flashes
# the wrong theme. The choice lives in localStorage (not a cookie) and never leaves the browser.
# The script is allowed by its SHA-256 hash in the Content Security Policy, so it needs no nonce
# and Turbo sees the same script on every page.
COLOR_SCHEME_SCRIPT = <<~JS.squish.freeze
  (function () {
    try {
      var choice = localStorage.getItem("whq-color-scheme");
      if (choice === "light" || choice === "dark") document.documentElement.dataset.colorScheme = choice;
    } catch (error) {}
  })();
JS

COLOR_SCHEME_SCRIPT_HASH = "'sha256-#{Digest::SHA256.base64digest(COLOR_SCHEME_SCRIPT)}'".freeze
