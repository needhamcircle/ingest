# frozen_string_literal: true

require "test_helper"

module NeedhamCircle
  module Sync
    class TribeTest < Test
      CAPTCHA = '<html><head><meta http-equiv="refresh" content="0;/.well-known/sgcaptcha/?r=%2Fwp-json"></head></html>'

      def setup
        @log = StringIO.new
        @delays = []
      end

      def test_retries_the_challenged_page_and_resumes_pagination
        pages = []
        responses = [
          { "total_pages" => 2, "events" => [{ "id" => 1 }] },
          CAPTCHA,
          CAPTCHA,
          CAPTCHA,
          { "total_pages" => 2, "events" => [{ "id" => 2 }] }
        ]
        feed = lambda do |path|
          pages << URI.decode_www_form(URI(path).query).to_h.fetch("page")
          responses.shift
        end

        events = fetch(feed)
        assert_equal %w[1 2 2 2 2], pages
        assert_equal %w[1 2], events.map(&:source_id)
        assert_equal [30, 60, 90], @delays
        assert_includes @log.string, "SiteGround CAPTCHA (HTTP 200)"
        refute_includes @log.string, "invalid JSON"
      end

      def test_persistent_challenge_discards_an_incomplete_feed
        feed = lambda do |path|
          page = URI.decode_www_form(URI(path).query).to_h.fetch("page")
          page == "1" ? { "total_pages" => 2, "events" => [{ "id" => 1 }] } : CAPTCHA
        end

        assert_nil fetch(feed)
        assert_equal [30, 60, 90], @delays
        assert_match(/ERROR .*page 2 received a SiteGround CAPTCHA/, @log.string)
      end

      def test_unrelated_html_still_reports_invalid_json
        assert_nil fetch("<html>Under maintenance</html>")
        assert_empty @delays
        assert_includes @log.string, "invalid JSON"
      end

      def test_202_with_a_siteground_redirect_triggers_a_challenge_retry
        assert_nil fetch(CAPTCHA, status: "202 Accepted")
        assert_equal [30, 60, 90], @delays
        assert_includes @log.string, "SiteGround CAPTCHA (HTTP 202)"
      end

      def test_202_with_an_event_feed_is_read_without_retrying
        events = fetch({ "events" => [{ "id" => 1 }] }, status: "202 Accepted")
        assert_equal ["1"], events.map(&:source_id)
        assert_empty @delays
        assert_empty @log.string
      end

      def test_challenge_header_triggers_a_retry_on_200
        assert_nil fetch({ "events" => [] }, headers: { "SG-Captcha" => "challenge" })
        assert_equal [30, 60, 90], @delays
        assert_includes @log.string, "SiteGround CAPTCHA (HTTP 200)"
      end

      def test_accepts_valid_json_containing_the_challenge_markup
        events = fetch({ "events" => [{ "id" => 1, "description" => CAPTCHA }] })
        assert_equal ["1"], events.map(&:source_id)
        assert_empty @delays
      end

      private

      def fetch(feed, **options)
        with_server(feed, **options) do |endpoint|
          tribe = Tribe.new(source: Source::LWV, endpoint: endpoint, logger: Logger.new(@log))
          delays = @delays
          tribe.define_singleton_method(:sleep) { |delay| delays << delay }
          tribe.fetch_events
        end
      end
    end
  end
end
