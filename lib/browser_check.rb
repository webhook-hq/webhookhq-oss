require "ferrum"
require "fileutils"

# Opens pages in headless Chrome at each width and colour scheme, saves full-page screenshots and
# reports what a person would notice: an error page, console errors and uncaught exceptions
# (including CSP violations), failed requests, and sideways scrolling with the elements that cause
# it. script/browser_check drives it against the development server; agents use it to check UI
# work (.claude/skills/whq-browser-verify).
class BrowserCheck
  Shot = Data.define(:url, :final_url, :width, :scheme, :file, :status, :errors, :failed_requests, :overflow, :unmounted) do
    def problems
      [
        ("HTTP #{status}" if status.to_i >= 400),
        ("ended on the sign-in page (not signed in?)" if signed_out?),
        ("#{unmounted} interactive #{unmounted == 1 ? "field" : "fields"} never rendered (turbo-mount)" if unmounted.positive?),
        *errors.map { |error| "console: #{error}" },
        *failed_requests.map { |request| "request failed: #{request}" },
        (overflow_problem if overflow[:pixels].positive?)
      ].compact
    end

    def ok? = problems.empty?

    private

    def signed_out?
      URI(final_url.to_s).path == "/sign-in" && URI(url).path != "/sign-in"
    end

    def overflow_problem
      offenders = overflow[:offenders].map { |offender| "#{offender[:element]} (right edge #{offender[:right]}px)" }
      "scrolls sideways by #{overflow[:pixels]}px at #{width}px: #{offenders.join(", ")}"
    end
  end

  # Elements that stick out past the viewport and aren't clipped by a scrolling or clipping
  # ancestor (a code block with overflow-x: auto is fine), deepest first.
  OVERFLOW_SCRIPT = <<~JS.freeze
    (() => {
      const limit = document.documentElement.clientWidth;
      const pixels = Math.max(0, document.documentElement.scrollWidth - limit);
      if (pixels <= 1) return { pixels: 0, offenders: [] };
      const clipped = (el) => {
        for (let parent = el.parentElement; parent && parent !== document.body; parent = parent.parentElement) {
          const style = getComputedStyle(parent);
          if (style.overflowX !== "visible" && parent.getBoundingClientRect().right <= limit + 1) return true;
        }
        return false;
      };
      const wide = [...document.body.querySelectorAll("*")].filter((el) => {
        const rect = el.getBoundingClientRect();
        return rect.width > 0 && rect.right > limit + 1 && getComputedStyle(el).position !== "fixed" && !clipped(el);
      }).slice(0, 300);
      const describe = (el) => el.tagName.toLowerCase() + (el.id ? "#" + el.id : "") +
        [...el.classList].slice(0, 3).map((name) => "." + name).join("");
      const offenders = wide.filter((el) => !wide.some((other) => other !== el && el.contains(other)))
        .slice(0, 5).map((el) => ({ element: describe(el), right: Math.round(el.getBoundingClientRect().right) }));
      return { pixels, offenders };
    })()
  JS

  # turbo-mount elements (Ant Design fields) whose component hasn't rendered yet. They load lazily
  # after the page, so screenshots wait for them; one that never renders is a broken component.
  UNMOUNTED_SCRIPT = <<~JS.freeze
    [...document.querySelectorAll("[data-controller*='turbo-mount']")]
      .filter((el) => !el.querySelector("[class*='ant-']")).length
  JS

  def self.available?
    Ferrum::Browser.new(**browser_options).quit
    true
  rescue Ferrum::Error, Errno::ENOENT
    false
  end

  def self.browser_options(host_rules: nil)
    options = {}
    options["host-resolver-rules"] = host_rules if host_rules
    options["no-sandbox"] = true if WhqEnv.fetch("CHROME_NO_SANDBOX").present?
    { headless: true, timeout: 60, process_timeout: 30, browser_options: options,
      browser_path: WhqEnv.fetch("BROWSER_PATH").presence }.compact
  end

  def initialize(out:, widths: [ 1440, 360 ], schemes: %w[light dark], cookies: [], host_rules: nil)
    @out = Pathname(out)
    @widths = widths
    @schemes = schemes
    @cookies = cookies
    @host_rules = host_rules
  end

  def run(urls)
    FileUtils.mkdir_p(@out)
    browser = Ferrum::Browser.new(**self.class.browser_options(host_rules: @host_rules))
    @cookies.each { |cookie| browser.cookies.set(**cookie) }
    messages = listen(browser.page)

    urls.product(@widths, @schemes).map do |url, width, scheme|
      shoot(browser, messages, url, width, scheme)
    end
  ensure
    browser&.quit
  end

  private

  def listen(page)
    messages = []
    page.command("Log.enable")
    page.on("Runtime.consoleAPICalled") do |params|
      next unless params["type"] == "error"

      messages << params["args"].map { |arg| arg["value"] || arg["description"] }.join(" ")
    end
    page.on("Runtime.exceptionThrown") do |params|
      details = params["exceptionDetails"]
      messages << (details.dig("exception", "description") || details["text"]).to_s.lines.first.to_s.strip
    end
    page.on("Log.entryAdded") do |params|
      entry = params["entry"]
      messages << entry["text"] if entry["level"] == "error" && entry["source"] != "network"
    end
    messages
  end

  def shoot(browser, messages, url, width, scheme)
    page = browser.page
    page.command("Emulation.setDeviceMetricsOverride", width:, height: 900, deviceScaleFactor: 1, mobile: width < 600)
    page.command("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: scheme } ])
    browser.network.clear(:traffic)
    messages.clear

    browser.goto(url)
    wait_for_idle(browser)
    unmounted = wait_for_components(browser)
    status = browser.network.status
    file = @out.join("#{slug(url)}-#{width}-#{scheme}.png")
    browser.screenshot(path: file.to_s, full: true)

    Shot.new(url:, final_url: browser.current_url, width:, scheme:, file: file.to_s, status:, errors: messages.uniq,
      failed_requests: failed_requests(browser), unmounted:, overflow: browser.evaluate(OVERFLOW_SCRIPT).deep_symbolize_keys)
  end

  def wait_for_idle(browser)
    browser.network.wait_for_idle(duration: 0.5, timeout: 15)
  rescue Ferrum::TimeoutError
    nil # a live page keeps a connection open; take what has loaded
  end

  def wait_for_components(browser, timeout: 5)
    deadline = Time.current + timeout
    loop do
      unmounted = browser.evaluate(UNMOUNTED_SCRIPT).to_i
      return unmounted if unmounted.zero? || Time.current > deadline

      sleep 0.1
    end
  ensure
    sleep 0.3 # let runtime styles and transitions settle before the screenshot
  end

  def failed_requests(browser)
    browser.network.traffic.filter_map do |exchange|
      url = exchange.request&.url.to_s
      if exchange.response && exchange.response.status >= 400
        "#{url} (HTTP #{exchange.response.status})"
      elsif exchange.error && exchange.error.error_text != "net::ERR_ABORTED"
        "#{url} (#{exchange.error.error_text})"
      end
    end.uniq
  end

  def slug(url)
    uri = URI(url)
    name = [ uri.host.to_s.split(".").first, uri.path ].join("-").gsub(/[^a-z0-9]+/i, "-").gsub(/\A-|-\z/, "")
    name.first(80).presence || "page"
  end
end
