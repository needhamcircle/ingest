# Needham Circle ingest

The daily sync that pulls events from Needham community sources into the
public Needham Circle Google Calendar.

## Setup

```
bundle install
cp .env.example .env   # fill in the two values
```

`SERVICE_ACCOUNT_KEY` is a base64-encoded Google service account JSON key;
the calendar must be shared (write access) with that service account. The
GitHub Actions workflow needs the same two values as repository Actions
secrets: `SERVICE_ACCOUNT_KEY` and `EVENTS_CALENDAR_ID`.

## Usage

```
bundle exec rake sync:list             # the source names (drives the CI matrix)
bundle exec rake test                  # run the tests
bin/console                            # REPL with a fetcher helper per source
```

To sync locally, export each source into a fresh directory using its source
name as the filename. Pass that directory to the writer once.

```
events_dir=$(mktemp -d)
bundle exec rake sync:needham_gov:json > "$events_dir/needham_gov.json" &&
  bundle exec rake "sync:write[$events_dir]"
```

Each source runs on its own GitHub Actions runner. It uploads a JSON file on
success, including an empty array when there are no events. A failed fetch
marks the run failed while the other workers finish their uploads.

One publish job downloads the source artifacts and processes them in filename
order. Only that job receives calendar credentials. Rate-limited requests
retry up to six times using the delay in Google’s `Retry-After` header. If the
header is missing or invalid, the writer uses exponential backoff with jitter.
Scheduled and manual runs share a concurrency group.

## Adding a source

Add a fetcher class under `lib/needham_circle/sync/` that calls
`Sync.register(self)`, implements `#source` and `#fetch_events`, and add its
`require` to `lib/needham_circle.rb` plus its `Source` entry in
`lib/needham_circle/source.rb`. The rake task, CI matrix entry, and console
helper all derive from the class name automatically.
