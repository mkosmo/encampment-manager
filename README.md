# README

This README would normally document whatever steps are necessary to get the
application up and running.

Things you may want to cover:

* Ruby version

* System dependencies

* Configuration

* Database creation

* Database initialization

* How to run the test suite

* Services (job queues, cache servers, search engines, etc.)

* Deployment instructions

* ...


## CAPWATCH

Run `bundle install` and `bin/rails db:prepare` to initialize the application and queue databases. Configure Active Record Encryption
before writing settings. Run `bin/rails db:encryption:init` and put the generated
`active_record_encryption` block in the environment's encrypted Rails credentials.
Back up the keys separately. All settings values are encrypted. The secret flag
also omits the value from normal JSON serialization. Use trusted console access
only, as `Setting.fetch` intentionally returns plaintext.

### Local operations

```sh
bin/rails capwatch:load FILE=/private/incoming.zip
bin/rails capwatch:dump FILE=/private/backup.zip
bin/rails capwatch:sync
```

All CAPWATCH imports must go through `CAPWATCH::Snapshot.replace!`. It disables
PaperTrail and association tracking for the import, including the snapshot ZIP,
and restores the previous audit state on success or failure.

Load refreshes all CAPWATCH tables in a single PostgreSQL transaction. Dump writes
the original latest successful ZIP to a new file. Sync enqueues a background download and prints its job ID,
even when the automatic schedule is off. For background local imports use
`CAPWATCH::LoadJob.perform_later(absolute_path)` with a file accessible to the worker.

Each of the 62 source datasets maps to a dedicated CAPWATCH model and a
`capwatch_*` table. See `CAPWATCH::Datasets::MODELS` for the filename mapping.
Source headers map to snake_case columns. ID, Type, Class and Model become
`source_id`, `record_type`, `classification` and `source_model`. Vehicle cap_id
maps to `vehicle_cap_id`. CAPID and ORGID stay strings to preserve leading zeros.

PostgreSQL generates UUID primary keys. Member CAPID and organization ORGID
have unique indexes. Refreshes preserve their UUIDs while those identifiers
remain in the export. Identical member and organization rows are collapsed.
Conflicting rows with the same key fail the import. Snapshot counts reflect
stored rows. Other imported rows receive new UUIDs each refresh.
Associations use indexed source identifiers without database foreign keys.

Member and Organization must both contain rows. Missing optional files clear
their tables. Unrecognized data files or columns abort the refresh to prevent
silent data loss. Local imports reset the scheduled download timestamp, so
disable scheduling first if you want a restored copy to persist.

```ruby
member = CAPWATCH::Member.find_by!(capid: "001")
member.organization&.name
member.contacts
member.duty_positions
member.cadet_activities.where(completed: Date.current.all_year)
CAPWATCH::Snapshot.first!.counts
```

The archive and imported records contain personal information and are stored
unencrypted by the application. Restrict database, backup and filesystem access.
Keep exports outside public directories and version control.

### Scheduled downloads

The downloader follows the CAP invokeCapWatch.ps1 example. It defaults to Texas Wing (ORGID 362) including subordinate units. Use your numeric CAPID as the username and your eServices password for HTTPS Basic authentication.
Confirm access with a manual sync before enabling. Supply credentials through
a secure environment for this one-time Rails console setup.

```ruby
Setting.put("capwatch.orgid", 362)
Setting.put("capwatch.unitonly", "0") # 1 limits the export to this unit
Setting.put("capwatch.username", ENV.fetch("CAPWATCH_CAPID"), secret: true)
Setting.put("capwatch.password", ENV.fetch("CAPWATCH_PASSWORD"), secret: true)
CAPWATCH::SyncJob.perform_later(force: true)
# After confirming the worker imported the ZIP successfully:
Setting.put("capwatch.enabled", true)
```

In development, run `bin/dev` to start the web server and Solid Queue together.
If running Rails separately, start `ruby bin/jobs` alongside it.
In production, run `ruby bin/jobs` or enable
`SOLID_QUEUE_IN_PUMA`. Solid Queue schedules CAPWATCH in `config/recurring.yml` for 1am daily in development and 2am daily in production. Set `capwatch.enabled` to false to pause scheduled downloads. On-demand syncs leave the next scheduled run unchanged.


## Container publishing

CI runs on pushes to main, release tags matching `v*.*.*`, pull requests and
manual runs from **Actions → CI**. Pull requests targeting main build the
image without publishing. After both scans, lint, tests and system tests pass,
main and release builds publish to `ghcr.io/mkosmo/encampment-manager`.
Cosign signs the image digest once.

Main updates `main` and `latest`. A stable release such as `v1.2.3` updates
`1.2.3` and `1.2`. Both publish a short `sha-...` tag and the full Git commit
SHA used by Kamal.

To deploy a published revision, configure the target hosts in `config/deploy.yml`
and supply `KAMAL_REGISTRY_PASSWORD` in the deploying shell with GHCR pull
access for the configured registry user. From the published commit, run
`bin/kamal deploy --skip-push --version "$(git rev-parse HEAD)"` to pull the
CI image without rebuilding it.
