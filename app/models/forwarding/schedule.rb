module Forwarding
  # When failed deliveries are tried again: after 30 seconds, 5 minutes and 30 minutes, then they
  # give up. A destination's Retry-After (429, 503) pushes the next try later, never earlier.
  module Schedule
    RETRY_DELAYS = [ 30.seconds, 5.minutes, 30.minutes ].freeze
    JITTER = 0.1 # so a burst of failures doesn't retry all at once

    module_function

    def initial_retries = RETRY_DELAYS.size

    # Public: Works out the delay before the next try, with jitter.
    #
    # retries_left - The Integer number of retries still to go (> 0).
    # retry_after - The Integer seconds the destination asked to wait, or nil (default: nil).
    #
    # Examples
    #
    #   Forwarding::Schedule.delay(3)                  # the first retry: 30 seconds, give or take 10%
    #   Forwarding::Schedule.delay(1, retry_after: 3600)
    #   # => 3600
    #
    # Returns the delay as a Numeric number of seconds or an ActiveSupport::Duration.
    def delay(retries_left, retry_after: nil)
      base = RETRY_DELAYS.fetch(RETRY_DELAYS.size - retries_left)
      [ base * (1 + rand(-JITTER..JITTER)), retry_after.to_i ].max
    end
  end
end
