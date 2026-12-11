# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module NeedhamCircle
  module Sync
    # Shared HTTP transport for the syncers. Each completed request returns a
    # response that the source can inspect before it reads the feed.
    module HTTP
      OPEN_TIMEOUT_RETRY_DELAYS = [2, 4].freeze

      class Response
        #: (Net::HTTPResponse response, URI uri, Logger? logger) -> void
        def initialize(response, uri, logger)
          @response = response
          @uri = uri
          @logger = logger
        end

        #: () -> Integer
        def status
          @response.code.to_i
        end

        #: (String header) -> String?
        def [](header)
          @response[header]
        end

        #: () -> bool
        def success?
          @response.is_a?(Net::HTTPSuccess)
        end

        #: () -> String?
        def body
          @response.body
        end

        #: (?allow_duplicate_key: bool) -> untyped
        def json(allow_duplicate_key: false)
          return unless success?

          JSON.parse(body.to_s, allow_duplicate_key: allow_duplicate_key)
        rescue JSON::ParserError => error
          @logger&.error(
            "Sync::HTTP #{@uri} returned invalid JSON " \
              "(Content-Type: #{self["Content-Type"].inspect}): #{error.message}; " \
              "body starts with: #{body.to_s[0, 500].inspect}"
          )
          nil
        end
      end

      class << self
        #: (String url, ?Hash[String, String] headers, ?logger: Logger?) -> Response?
        def get(url, headers = {}, logger: nil)
          uri = URI(url)
          perform(uri, Net::HTTP::Get.new(uri.request_uri), headers, logger)
        end

        #: (String url, String body, ?Hash[String, String] headers, ?logger: Logger?) -> Response?
        def post_json(url, body, headers = {}, logger: nil)
          uri = URI(url)
          request = Net::HTTP::Post.new(uri.request_uri)
          request.body = body
          request["Content-Type"] = "application/json"
          perform(uri, request, headers, logger)
        end

        #: (String url, Hash[String, String] params, ?Hash[String, String] headers, ?logger: Logger?) -> Response?
        def post_form(url, params, headers = {}, logger: nil)
          uri = URI(url)
          request = Net::HTTP::Post.new(uri.request_uri)
          request.set_form_data(params)
          perform(uri, request, headers, logger)
        end

        private

        #: (URI uri, Net::HTTPRequest request, Hash[String, String] headers, Logger? logger) -> Response?
        def perform(uri, request, headers, logger)
          request["User-Agent"] = USER_AGENT
          headers.each { |name, value| request[name] = value }

          retries = 0
          begin
            response = Response.new(send_request(uri, request), uri, logger)
          rescue Net::OpenTimeout
            delay = OPEN_TIMEOUT_RETRY_DELAYS[retries]
            raise unless delay && request.method == "GET"

            retries += 1
            logger&.warn("Sync::HTTP GET #{uri} raised Net::OpenTimeout, retry #{retries} in #{delay}s")
            sleep(delay)
            retry
          end

          logger&.error("Sync::HTTP #{request.method} #{uri} returned status #{response.status}") unless response.success?
          response
        rescue StandardError => error
          logger&.error("Sync::HTTP #{request.method} #{uri} raised: #{error.class}: #{error.message}")
          nil
        end

        #: (URI uri, Net::HTTPRequest request) -> Net::HTTPResponse
        def send_request(uri, request)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl = uri.scheme == "https"
          http.open_timeout = 10
          http.read_timeout = 30
          http.request(request)
        end
      end
    end
  end
end
