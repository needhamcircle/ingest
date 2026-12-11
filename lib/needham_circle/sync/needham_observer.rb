# frozen_string_literal: true

require "cgi/escape"

module NeedhamCircle
  module Sync
    # The Observer's block editor emits entity-encoded titles and wraps
    # descriptions in a schedule widget and trailing calendar controls.
    class NeedhamObserver < Tribe
      Sync.register(self)

      ENDPOINT = "https://needhamobserver.com/wp-json/tribe/events/v1/events"

      SCHEDULE_BLOCK = %r{<div\b[^>]*tribe-events-schedule\b.*?</div>}mi
      TRAILING_BLOCKS = %r{<div\b[^>]*tribe-block__events-link\b.*\z}mi

      #: (?endpoint: String, ?fetch_page: ^(Integer) -> Hash[String, untyped]?, ?logger: Logger?) -> void
      def initialize(endpoint: ENDPOINT, **options)
        super(source: Source::NO, endpoint: endpoint, **options)
      end

      private

      #: (HTTP::Response response) -> Hash[String, untyped]?
      def parse_page(response)
        if response.status == 202 || response["sg-captcha"].to_s.strip.casecmp?("challenge")
          @logger&.error("Sync::NeedhamObserver received a SiteGround CAPTCHA (HTTP #{response.status})")
          return nil
        end
        response.json
      end

      #: (String? raw) -> String
      def clean_title(raw)
        CGI.unescapeHTML(raw.to_s)
      end

      #: (String? html) -> String
      def clean_description(html)
        return "" if html.nil? || html.empty?

        stripped = html.gsub(SCHEDULE_BLOCK, " ").sub(TRAILING_BLOCKS, "")
        Sync.html_to_text(stripped)
      end
    end
  end
end
