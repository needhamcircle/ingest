# frozen_string_literal: true

require "test_helper"
require "logger"
require "tmpdir"

module NeedhamCircle
  module Sync
    class EventFilesTest < Minitest::Test
      def test_publishes_saved_events_in_filename_order
        Dir.mktmpdir do |dir|
          farm = Event.new(source_id: "farm-1", title: "Farm event")
          town = Event.new(source_id: "town-1", title: "Town event")
          File.write(File.join(dir, "needham_gov.json"), JSON.pretty_generate([town]))
          File.write(File.join(dir, "needham_farm.json"), JSON.pretty_generate([farm]))
          calendar = FakeCalendar.new
          calendar.existing = { "town-1" => "google-id" }

          assert EventFiles.write(dir, calendar: calendar, calendar_id: "calendar", logger: Logger.new(File::NULL))
          assert_equal [[nil, farm], ["google-id", town]], calendar.upserts
        end
      end

      def test_invalid_file_fails_the_batch_and_later_sources_still_publish
        Dir.mktmpdir do |dir|
          File.write(File.join(dir, "lets_bike.json"), "null")
          town = Event.new(source_id: "town-1", title: "Town event")
          File.write(File.join(dir, "needham_gov.json"), JSON.generate([town]))
          calendar = FakeCalendar.new

          refute EventFiles.write(dir, calendar: calendar, calendar_id: "calendar", logger: Logger.new(File::NULL))
          assert_equal [[nil, town]], calendar.upserts
        end
      end
    end
  end
end
