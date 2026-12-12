# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "needham_circle"
require "minitest/autorun"
require "socket"

require "support/sync_calendar"

module NeedhamCircle
  class Test < Minitest::Test
    private

    def with_server(response, status: "200 OK", headers: {})
      server = TCPServer.new(0)
      thread =
        Thread.new do
          loop do
            client = server.accept

            request = client.gets("\r\n\r\n")
            length = request[/^Content-Length:\s*(\d+)/i, 1]
            client.read(Integer(length)) if length

            payload = response.respond_to?(:call) ? response.call(request.split(" ", 3)[1]) : response
            html = payload.is_a?(String)
            body = html ? payload : JSON.dump(payload)
            client.print([
              "HTTP/1.1 #{status}",
              "Content-Type: #{html ? "text/html" : "application/json"}",
              "Content-Length: #{body.bytesize}",
              *headers.map { |name, value| "#{name}: #{value}" },
              "",
              body
            ].join("\r\n"))
          ensure
            client&.close
          end
        end

      begin
        yield "http://localhost:#{server.addr[1]}"
      ensure
        thread.kill
        thread.join
        server.close
      end
    end
  end
end
