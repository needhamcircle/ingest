# frozen_string_literal: true

require "test_helper"

module NeedhamCircle
  module Sync
    class HTTPTest < Minitest::Test
      def setup
        @log = StringIO.new
        @logger = Logger.new(@log)
        @delays = []
      end

      def test_get_recovers_from_open_timeouts
        http = client_returning(Net::OpenTimeout.new, Net::OpenTimeout.new, response("200"))

        assert_equal({ "events" => [] }, http.get("https://example.org/events", logger: @logger).json)
        assert_equal [2, 4], @delays
      end

      def test_persistent_open_timeout_fails_after_two_retries
        http = client_returning(*Array.new(3) { Net::OpenTimeout.new })

        assert_nil http.get("https://example.org/events", logger: @logger)
        assert_equal [2, 4], @delays
        assert_match(/ERROR .*Net::OpenTimeout/, @log.string)
      end

      def test_post_is_not_replayed_on_open_timeout
        http = client_returning(Net::OpenTimeout.new)

        assert_nil http.post_json("https://example.org/events", "{}", logger: @logger)
        assert_empty @delays
      end

      def test_accepted_response_can_contain_json
        http = client_returning(response("202"))

        result = http.get("https://example.org/events", logger: @logger)
        assert_equal 202, result.status
        assert_equal({ "events" => [] }, result.json)
      end

      def test_inspecting_a_response_defers_json_parsing
        raw = response("200", "<html>")
        raw["Content-Type"] = "text/html"
        result = client_returning(raw).get("https://example.org/events", logger: @logger)

        assert_equal "text/html", result["content-type"]
        assert_equal "<html>", result.body
        assert_empty @log.string
        assert_nil result.json
        assert_includes @log.string, "returned invalid JSON"
      end

      def test_http_error_is_inspectable_and_does_not_become_feed_data
        result = client_returning(response("503")).get("https://example.org/events", logger: @logger)

        assert_equal 503, result.status
        refute result.success?
        assert_nil result.json
        assert_includes @log.string, "returned status 503"
      end

      def test_post_helpers_return_responses_too
        http = client_returning(response("200"), response("200"))
        url = "https://example.org/events"

        assert_equal({ "events" => [] }, http.post_json(url, "{}").json)
        assert_equal({ "events" => [] }, http.post_form(url, {}).json)
      end

      private

      def client_returning(*outcomes)
        delays = @delays
        client = HTTP.dup
        client.define_singleton_method(:sleep) { |delay| delays << delay }
        client.define_singleton_method(:send_request) do |_uri, _request|
          raise Minitest::Assertion, "unexpected extra HTTP request" if outcomes.empty?
          outcome = outcomes.shift
          raise outcome if outcome.is_a?(Exception)
          outcome
        end
        client
      end

      def response(code, body = '{"events":[]}')
        result = Net::HTTPResponse::CODE_TO_OBJ.fetch(code).new("1.1", code, "")
        result.define_singleton_method(:body) { body }
        result
      end
    end
  end
end
