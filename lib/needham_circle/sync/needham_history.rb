# frozen_string_literal: true

require "cgi/escape"

module NeedhamCircle
  module Sync
    # Needham History Center's Tribe feed uses HTML entities in event titles.
    class NeedhamHistory < Tribe
      Sync.register(self)

      ENDPOINT = "https://needhamhistory.org/wp-json/tribe/events/v1/events"

      #: (?fetch_page: ^(Integer) -> Hash[String, untyped]?, ?logger: Logger?) -> void
      def initialize(**options)
        super(source: Source::NH, endpoint: ENDPOINT, **options)
      end

      private

      #: (String? raw) -> String
      def clean_title(raw)
        CGI.unescapeHTML(raw.to_s)
      end
    end
  end
end
