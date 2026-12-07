# frozen_string_literal: true

require "rake/testtask"
require "logger"

Rake::TestTask.new do |t|
  t.libs << "lib"
  t.libs << "test"
  t.test_files = FileList["test/**/*_test.rb"]
end

task default: :test

# The sync tasks and `sync:list` derive from the registered fetcher classes, so
# the library is loaded here to enumerate them.
$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "needham_circle"

namespace :sync do
  desc "Publish saved source events to Google Calendar in filename order"
  task :write, [:directory] do |_, args|
    directory = args.fetch(:directory)
    secrets = NeedhamCircle::Env.secrets
    success = NeedhamCircle::Sync::EventFiles.write(
      directory,
      calendar: NeedhamCircle::GoogleCalendar.new(secrets.fetch("SERVICE_ACCOUNT_KEY")),
      calendar_id: secrets.fetch("EVENTS_CALENDAR_ID"),
      logger: Logger.new($stderr)
    )
    abort "one or more sources failed to publish" unless success
  end

  NeedhamCircle::Sync.fetchers.each do |fetcher|
    name = NeedhamCircle::Sync.name_for(fetcher)

    desc "Print #{name} events as JSON"
    task(:"#{name}:json") do
      events = fetcher.new(logger: Logger.new($stderr)).fetch_events
      abort "#{name} fetch failed" if events.nil?
      puts(JSON.pretty_generate(events))
    end
  end

  desc "Print the sync source names as a JSON array (drives the CI matrix)"
  task(:list) do
    require "json"
    puts JSON.generate(NeedhamCircle::Sync.source_names)
  end
end
