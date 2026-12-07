# frozen_string_literal: true

require "test_helper"

module NeedhamCircle
  module Sync
    class RunnerTest < Minitest::Test
      def setup
        @calendar = FakeCalendar.new
        events = %w[a b].map { |id| Event.new(source_id: id) }
        @runner = Runner.new(calendar: @calendar, calendar_id: "calendar", source: Source::TN, events: events)
        @delays = []
      end

      def test_rate_limited_lookup_and_write_resume_at_the_rejected_request
        @calendar.list_error = Google::Apis::RateLimitError.new("rate limited", status_code: 429)
        @calendar.upsert_error = Google::Apis::RateLimitError.new("rate limited", status_code: 403,
                                                               header: { "retry-after" => "10" })
        record_sleeps do
          if @calendar.list_error
            @calendar.list_error = nil
          else
            @calendar.upsert_error = nil
          end
        end

        assert @runner.call
        assert_equal [1, 10], @delays.map(&:floor)
        assert_equal %w[a a b], @calendar.upserts.map { |_, event| event.source_id }
      end

      def test_uses_the_server_delay_on_every_retry
        record_sleeps
        @calendar.upsert_error = Google::Apis::RateLimitError.new("rate limited", header: { "Retry-After" => "1" })

        refute @runner.call
        assert_equal [1] * 6, @delays
      end

      def test_persistent_rate_limit_has_bounded_exponential_backoff
        record_sleeps
        @calendar.upsert_error = Google::Apis::RateLimitError.new("rate limited")

        refute @runner.call
        assert_equal [1, 2, 4, 8, 16, 32], @delays.map(&:floor)
        assert_equal ["a"] * 7, @calendar.upserts.map { |_, event| event.source_id }
      end

      def test_permission_errors_are_not_retried
        record_sleeps
        @calendar.upsert_error = Google::Apis::ClientError.new("forbidden", status_code: 403)

        refute @runner.call
        assert_empty @delays
        assert_equal %w[a b], @calendar.upserts.map { |_, event| event.source_id }
      end

      private

      def record_sleeps(&after_sleep)
        delays = @delays
        @runner.define_singleton_method(:sleep) do |delay|
          delays << delay
          after_sleep&.call
        end
      end
    end
  end
end
