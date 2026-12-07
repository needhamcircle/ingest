# frozen_string_literal: true

module NeedhamCircle
  module Sync
    # Upserts one source's fetched events into the calendar.
    class Runner
      MAX_RATE_LIMIT_RETRIES = 6

      #: (calendar: GoogleCalendar, calendar_id: String, source: Source, events: Array[Event]?, ?logger: Logger?) -> void
      def initialize(calendar:, calendar_id:, source:, events:, logger: nil)
        @calendar = calendar
        @calendar_id = calendar_id
        @source = source
        @events = events
        @logger = logger
      end

      #: () -> bool
      def call
        return false if @events.nil?
        return true if @events.empty?

        result = with_backoff { @calendar.source_ids(@calendar_id, @source.value) }
        if (error = result.error)
          log("source_ids failed: #{error.class}: #{error.message}")
          return false
        end
        existing_ids = result.value

        ok = true
        @events.each do |event|
          result =
            with_backoff do
              @calendar.upsert_source_event(@calendar_id, @source.value, existing_ids[event.source_id], event)
            end
          if (error = result.error)
            ok = false
            log("upsert failed for #{event.source_id}: #{error.class}: #{error.message}")
            break if error.is_a?(Google::Apis::RateLimitError)
          end
        end
        ok
      end

      private

      # Only replay requests Google explicitly rejected for rate limiting. A
      # transport failure on an insert can also mean the event was created.
      def with_backoff
        retries = 0
        loop do
          result = yield
          error = result.error
          return result unless error.is_a?(Google::Apis::RateLimitError)
          return result if retries == MAX_RATE_LIMIT_RETRIES

          delay = retry_after(error) || (2**retries + rand)
          retries += 1
          @logger&.warn("Sync[#{@source.slug}] rate limited, retry #{retries} in #{delay.round(1)}s")
          sleep(delay)
        end
      end

      def retry_after(error)
        value = error.header&.find { |name, _| name.downcase == "retry-after" }&.last
        value = Array(value).first.to_s
        return value.to_i if /\A\d+\z/.match?(value)
        return if value.empty?

        [Time.httpdate(value) - Time.now, 0].max
      rescue ArgumentError
        nil
      end

      #: (String message) -> void
      def log(message)
        @logger&.error("Sync[#{@source.slug}] #{message}")
      end
    end
  end
end
