# frozen_string_literal: true

require "json"

module NeedhamCircle
  module Sync
    module EventFiles
      class << self
        def write(directory, calendar:, calendar_id:, logger:)
          files = Dir.glob("*.json", base: directory)
          raise ArgumentError, "no event files in #{directory}" if files.empty?

          fetchers = Sync.fetchers.to_h { |klass| [Sync.name_for(klass), klass] }
          success = true

          files.each do |filename|
            name = File.basename(filename, ".json")
            source = fetchers.fetch(name).new.source
            events = read(File.join(directory, filename))

            logger.info("#{name}: publishing #{events.size} events")
            runner = Runner.new(calendar: calendar, calendar_id: calendar_id, source: source, events: events, logger: logger)
            success = false unless runner.call
          rescue JSON::ParserError, KeyError, TypeError, ArgumentError, SystemCallError => error
            logger.error("#{filename}: #{error.message}")
            success = false
          end

          success
        end

        private

        def read(path)
          rows = JSON.parse(File.read(path), symbolize_names: true)
          raise ArgumentError, "expected an array of events" unless rows.is_a?(Array)

          rows.map do |row|
            event = Event.new(**row)
            raise ArgumentError, "event is missing its source_id" if event.source_id.to_s.empty?
            event
          end
        end
      end
    end
  end
end
