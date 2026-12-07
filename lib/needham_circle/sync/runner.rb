# frozen_string_literal: true

module NeedhamCircle
  module Sync
    # Upserts one source's fetched events into the calendar.
    class Runner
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

        result = @calendar.source_ids(@calendar_id, @source.value)
        if (error = result.error)
          log("source_ids failed: #{error.class}: #{error.message}")
          return false
        end
        existing_ids = result.value

        ok = true
        @events.each do |event|
          result =
            @calendar.upsert_source_event(@calendar_id, @source.value, existing_ids[event.source_id], event)
          if (error = result.error)
            ok = false
            log("upsert failed for #{event.source_id}: #{error.class}: #{error.message}")
          end
        end
        ok
      end

      private

      #: (String message) -> void
      def log(message)
        @logger&.error("Sync[#{@source.slug}] #{message}")
      end
    end
  end
end
