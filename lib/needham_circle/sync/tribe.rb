# frozen_string_literal: true

require "uri"

module NeedhamCircle
  module Sync
    # Fetches and normalizes events from a WordPress "The Events Calendar"
    # (Tribe) REST endpoint. Sources with custom responses or event markup
    # can specialize page parsing and field cleanup.
    class Tribe
      PER_PAGE = 50

      # Tribe's `timezone` field is a fixed offset abbreviation (e.g. "UTC-5")
      # that doesn't track DST. Every Tribe source here is local to Needham, so
      # we hand Google an IANA zone and let it apply DST correctly.
      TIMEZONE = "America/New_York"

      #: (source: Source, endpoint: String, ?fetch_page: ^(Integer) -> Hash[String, untyped]?, ?logger: Logger?) -> void
      def initialize(source:, endpoint:, fetch_page: nil, logger: nil)
        @source = source
        @endpoint = endpoint
        @fetch_page = fetch_page || method(:fetch_page_from_api)
        @logger = logger
      end

      #: () -> Source
      attr_reader :source

      #: () -> Array[Event]?
      def fetch_events
        events = []
        page = 1
        loop do
          payload = @fetch_page.call(page)
          return nil if payload.nil?

          (payload["events"] || []).each do |raw|
            events << build_event(raw)
          end

          total_pages = payload["total_pages"] || 1
          break if page >= total_pages
          page += 1
        end
        events
      end

      private

      #: (Integer page) -> Hash[String, untyped]?
      def fetch_page_from_api(page)
        uri = URI(@endpoint)
        uri.query =
          URI.encode_www_form(per_page: PER_PAGE, page: page, status: "publish")
        response = Sync::HTTP.get(uri.to_s, logger: @logger)
        parse_page(response) if response
      end

      #: (HTTP::Response response) -> Hash[String, untyped]?
      def parse_page(response)
        response.json
      end

      #: (String? raw) -> String
      def clean_title(raw)
        raw.to_s
      end

      #: (String? html) -> String
      def clean_description(html)
        Sync.html_to_text(html)
      end

      #: (Hash[String, untyped] raw) -> Event
      def build_event(raw)
        Event.new(
          source_id: raw.fetch("id").to_s,
          title: clean_title(raw["title"]),
          description: clean_description(raw["description"]),
          location: format_location(raw["venue"]),
          url: raw["url"].to_s,
          start_at: Sync.format_time(raw["start_date"]),
          end_at: Sync.format_time(raw["end_date"]),
          timezone: TIMEZONE
        )
      end

      #: (Hash[String, untyped]? venue) -> String
      def format_location(venue)
        return "" if venue.nil? || venue.empty?

        [
          venue["venue"],
          venue["address"],
          venue["city"],
          venue["state"],
          venue["zip"]
        ].compact.reject { |part| part.to_s.strip.empty? }.join(", ")
      end
    end
  end
end
