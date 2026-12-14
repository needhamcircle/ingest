# frozen_string_literal: true

require "uri"

module NeedhamCircle
  module Sync
    # Fetches and normalizes events from a WordPress "The Events Calendar"
    # (Tribe) REST endpoint.
    class Tribe
      PER_PAGE = 50
      CAPTCHA_RETRY_DELAYS = [30, 60, 90].freeze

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
        retries = 0
        loop do
          response = Sync::HTTP.get(uri.to_s, logger: @logger)
          return unless response
          return response.json unless siteground_captcha?(response)

          message = "Sync[#{source.slug}] page #{page} received a SiteGround CAPTCHA (HTTP #{response.status})"
          delay = CAPTCHA_RETRY_DELAYS[retries]
          unless delay && response.success?
            @logger&.error(message)
            return nil
          end

          retries += 1
          @logger&.warn("#{message}, retry #{retries} in #{delay}s")
          sleep(delay)
        end
      end

      #: (HTTP::Response response) -> bool
      def siteground_captcha?(response)
        return true if response["sg-captcha"].to_s.strip.casecmp?("challenge")

        body = response.body.to_s
        body.lstrip.start_with?("<") &&
          body.match?(%r{<meta\b[^>]*\bcontent\s*=\s*["']\s*\d+\s*;\s*(?:url=)?/\.well-known/sgcaptcha/}i)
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
