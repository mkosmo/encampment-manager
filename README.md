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


## People, accounts and federation

Sign in with an account email address or the linked Person’s full CAPID
(including leading zeros) and the same application password. Account recovery,
confirmation and unlock requests use the account email address.

Public account-help forms allow one eligible request per minute per form
and three across all three forms per account in a fixed one-hour window.
The counters use the user ID in shared Solid Cache in production. They do
not use client IP, forwarding headers or cookies. Unknown, ineligible and
throttled requests receive the same notice and do not rotate tokens.
Existing links can still be used during the cooldown. These limits protect
individual accounts and do not cap traffic across different accounts.

Solid Queue processes accepted requests. Jobs expire after 15 minutes or
when the password or account email changes. The expiry applies to queued
requests, not to links already delivered.

A Person is a persistent local identity. Create one when needed, after verifying
the CAPID. CAPWATCH refreshes never create or delete people. Link a Devise
user explicitly. The database allows one user per person and one person per
non-null CAPID. For a guest without a CAPID, supply a local name.

```ruby
member = CAPWATCH::Member.find_by!(capid: "001")
person = Person.find_or_create_by!(capid: member.capid)
user.update!(person: person)
person.full_name
person.organization
person.contacts
person.duty_positions
```

Use `current_person` in controllers and views. CAPWATCH supplies current
member details. The optional local name is a fallback. A person with a CAPID
can access the app only while that CAPID appears in the last successful import.
Devise checks this on login and session restoration. Absence ends the session
on the next authenticated request. Returning members can sign in again without
relinking. Failed imports preserve the previous roster. Accounts without a
CAPID keep the existing Devise rules. Roster presence does not grant a role.

Each person may have several federation mappings. An issuer and case-sensitive
subject together identify one account. Only link a verified identity to a
person whose ownership has been established independently. Never match by email
or trust claims posted by a browser. The application stores no provider tokens.

```ruby
# After token verification by the provider integration:
identity = { issuer: claims.fetch("iss"), subject: claims.fetch("sub") }
person.federation_mappings.create!(identity) # explicit enrollment only
User.find_by_federation(**identity) # active account or nil
```

The mapping layer supports Google issuer aliases. Provider redirects, token
verification and sign-in callbacks are separate work. A lookup alone does
not establish a session.

## Account administration

Open **Accounts** or **Staff accounts** from an event. The directory lists
existing people under your authority. Organization and global admins can also
invite a CAPWATCH member by CAPID before a local Person exists. Event admins
can invite their director and staff by selecting rows in the event directory.
Activity directors can open **Manage event → Staff accounts** to invite, resend,
revoke their own event invitations or manually provision eligible staff. Manual
provisioning requires the director’s current credentials and shows a temporary
password once. Directors cannot disable, archive or restore accounts. Staff
with positions outside their directed events, directorships or roles beyond
event viewer require an administrator. Delivery and activation recheck the
director and staff assignment for the original event.
No role is granted by sending an invitation.

The scope excludes yourself and anyone with an explicit grant, staff position
or directorship outside your administrative coverage. Use the event filter
and **No account** to select invitees. Selections apply to one page (up to
100 people). Changing filters or pages resets the selection. A rejected
selection applies no changes. Review shared or missing addresses in CAPWATCH.
Invitations use the unique primary member email and expire after 72 hours.
Resend replaces the link. Revoke invalidates it. Solid Queue handles delivery.
Sent means the mail service accepted the message.

Disable and archive both block login and invalidate sessions. Restore
re-enables the existing account with its original roles and MFA settings.
CAPWATCH and Devise checks still apply. PaperTrail records invitation and
account changes. Tokens and passwords stay out of audit records.

### Production email

Set GitHub production environment variables `MAIL_FROM` (verified sender)
and `APP_HOST` (public HTTPS hostname). Choose one delivery method for
invitations and Devise mail, then redeploy.

| MAIL_DELIVERY_METHOD | Additional variables | Environment secrets |
| --- | --- | --- |
| `smtp` (default) | `SMTP_ADDRESS`, `SMTP_PORT` (default 587, authenticated STARTTLS) | `SMTP_USERNAME`, `SMTP_PASSWORD` |
| `smtp2go` | None | `SMTP2GO_API_KEY` |

For SMTP2GO, verify the sending domain and create an API key allowed to use
the [MIME email endpoint](https://developers.smtp2go.com/reference/send-mime-email).
Use an API key, distinct from SMTP login credentials. Allow outbound HTTPS
to `api.smtp2go.com`. The adapter handles To and Cc, rejects Bcc and treats
partial acceptance as failure. It does not retry through another provider.
Review failed deliveries before resending. Disable click tracking for
authentication links and keep invitation URLs out of proxy logs and caches.

## Two-factor authentication

Run `bundle install` and `bin/rails db:migrate` before serving requests. Keep the
existing Active Record Encryption keys stable across web processes and deployments.
The application uses those keys for authenticator secrets and settings.

Every admin assignment requires enrollment by default. Viewers and people
without roles can opt in from **Security**. A required assignment always wins.
The rule follows the direct role assignment and its CAPWATCH organization
scope. For instance, an inherited event permission from a wing admin grant
uses the wing rule. If an organization is unavailable, the most restrictive
organization rule for that role applies.

Enrolled global admins can use **Security → Manage two-factor policy** to
change the global, region, wing, group, unit and event rules. Save with your
current password and a fresh code. The policy is stored in Settings under
`authentication.two_factor.required`. Rules take effect on the next protected
request, including for users already signed in. Making a role optional leaves
existing authenticators enabled.

1. Sign in with your email or CAPID and app password. Leave the code field
   empty before enrollment. Required accounts go directly to setup.
2. Scan the QR code or enter the key in a TOTP app. Confirm within ten minutes
   with your password and the six-digit code. Save the five single-use
   recovery codes separately. They are displayed only once.
3. Use a fresh code with each sign-in. If you lose your device, use a recovery
   code to sign in, then a second code to replace your authenticator under
   **Security**. Replacing or disabling a factor invalidates other sessions.
   Users with required assignments cannot disable it.

**Remember me** also works after a successful two-factor sign-in. A remembered
browser can restore access without a fresh code until the cookie expires or
is revoked. Use it only on a private device. Password reset does not
sign you in. There is no self-service bypass if both the device and recovery
codes are lost. Keep a second enrolled global administrator for continuity.
Future federation callbacks must also verify the second factor before
establishing an enrolled user's session.

## Authorization

Run `bundle install` and `bin/rails db:migrate` with PostgreSQL 15 or later.
No administrator is seeded. To grant the first global admin, verify the linked
Person and account, then run this once in a trusted Rails console with the
intended account email.

```ruby
user = User.find_by!(email: "admin@example.org")
raise "Check account and person" unless user.person && user.active_for_authentication?
PaperTrail.request(whodunnit: "bootstrap") do
  user.person.role_assignments.find_or_create_by!(scope_type: "global", role: "admin")
end
```

Open **Manage roles** at `/role_assignments` to grant or revoke roles for an
existing Person by CAPID or Person UUID. Assignments are additive. Removing a
direct grant leaves any other applicable grants in effect.

- Global Admin and Viewer roles cover all organizations and events.
- Organization roles follow CAPWATCH ORGID and NextLevel through all descendants,
  including groups, and cover events hosted anywhere in that branch.
- Event roles cover one event only. They grant no authority over its host.

Viewers can read their dashboard. Admins can also grant or revoke either role
within their scope. Global and organization admins can create events at hosts
they manage. A global admin cannot revoke their own global admin grant.
An account without grants has an empty dashboard. CAPID-linked people retain
their assignments during roster absences and regain access upon return.

For new controllers, call Pundit `authorize` on every action and `policy_scope`
on index actions. Add new roles to `RoleAssignment::ROLES` and explicitly map
their permissions in `RoleAccess`.

## Mission Control

A global admin can grant **Sysop** under **Admin → Manage roles**. Choose
**Global** and enter the person's CAPID or Person UUID. Sysop requires MFA
even if all optional MFA rules are cleared. Revoke it from Direct assignments.
Role changes are audited by PaperTrail.

Open **Admin → Mission Control** at `/admin/jobs` to inspect Solid Queue,
workers, recurring tasks and failures. Sysops can pause queues and retry or
discard jobs across the application. Restrict this role to trusted operators.
It grants no event or user administration rights and is separate from Admin.
The dashboard uses the existing login and doesn't need another password.
Restart Rails after installing the bundle. No new queue database is required.

## Event permissions

Open an event and choose **Permissions** as the activity director or an applicable
event, organization or global administrator. These users retain full operational
access. Event permissions do not grant account management, staff editing,
student roster access, event editing or administrative roles.

The migration installs the same editable starting sets on existing and new events.

| Recipient | Set | Event-wide permissions |
| --- | --- | --- |
| All staff | Accountability Scanner | Dashboard, attendee details, location updates, attendance confirmations and expected-late flags |
| Administration | In-Processing Operator | Drop-off, sign-in, late flags and printing |
| Logistics | Logistics Operator | View, issue and receive equipment |

### Member notes

Open **Notes** on a student or staff record, or **Member notes** on an attendee.
Notes stay with the person in that event when the attendance roster is created.
Seeing a name in the staff chart alone does not grant access. Staff need access
to that member through the student roster, staff management or attendee details.

| Classification | Additional requirement |
| --- | --- |
| General | None |
| Senior Restricted | Current CAPWATCH record type SENIOR |
| Health Services Restricted | Health Services permission covering this member |
| Privileged | Activity director or an individual Privileged notes grant for this event |

New notes default to General. Authorized readers see privileged notes redacted
on both the attendee record and the member notes page. **Show privileged notes**
and **Redact privileged notes** apply to all records in the current sign-in
session. People without access see no indication that a privileged note exists.

Anyone who can read a classification can add a note in it. Changing classification
requires access to both classes and changes who can read the existing text.
PaperTrail records the author and classification changes without copying note text.
Notes are encrypted and excluded from accountability exports and printed labels.

### Logistics access

Logistics covers the activity director, staff, eligible students and people on
the event attendance roster. This applies to administrators and directors too.
For an outside driver, use **Permissions → Assignments** to grant **Logistics ·
Full person directory (individuals only)** to a named staff member or director
with **Entire event** coverage. This grants directory lookup for logistics at
that event only. Issuing and receiving equipment still require the corresponding
permissions and organization limits still apply. Directory access cannot be
assigned through a group or permission set. Revoking it hides outstanding
equipment for outside people until an authorized operator handles the return.

Department names match exactly after trimming and ignoring case. Use **Assignments**
to give another department such as Admin and Personnel the In-Processing Operator
set. A blank department inherits the nearest manager's department. A branch
includes the selected position and all its reports. Senior and cadre grants
require the CAPWATCH SENIOR or CADET member type respectively. Guests can receive
individual, organization, branch, department and all-staff grants.

Permissions add together. To restrict dashboard visibility, edit or revoke the
event-wide scanner grant first. A narrower grant cannot cancel a wider one.
Organization recipients select staff directly assigned there. Coverage limits
which people they can act on, using only the positions matching that grant.
Assigned-only coverage includes members of the matching organizations. Tree
coverage adds their descendants. People without an organization need an
event-wide grant to be visible. Individual grants require an approved position
and are removed with the final staff position.

A staff manager can propose direct reports. An administrator or director must
approve those positions under **Permissions** before they grant operational
access. Only administrators and directors can assign departments and move
existing positions between managers. Use **Effective access** to check the
combined result. **Permission sets** can be copied from another event you
manage without copying assignments.

Operational actions include their required views. Exports have their own scope.
Starting, closing or deleting checks and managing windows require entire-event
coverage. Bulk no-shows at window close also require event-wide no-show access.
Roster snapshots, late additions and event phase transitions remain restricted
to administrators and directors. Grants, set entries and approvals use PaperTrail.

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

The downloader follows the CAP invokeCapWatch.ps1 example. It downloads the organization selected by `capwatch.orgid` and includes subordinate units by default. Use your numeric CAPID as the username and your eServices password for HTTPS Basic authentication.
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
MFA-enrolled sysops can use **Admin → CAPWATCH → Refresh CAPWATCH now** for a
one-time download, even while scheduled downloads are paused. The page shows
the latest successful snapshot and links to Mission Control. Refreshes use the
existing import lock. If the daily run overlaps a manual download it skips that
run and resumes at the next scheduled time.

If running Rails separately, start `ruby bin/jobs` alongside it.
Kamal runs `./bin/jobs` in the production `jobs` container. Keep `SOLID_QUEUE_IN_PUMA` disabled to avoid a second supervisor. Solid Queue schedules CAPWATCH in `config/recurring.yml` for 1am daily in development and 2am daily in production. Set `capwatch.enabled` to false to pause scheduled downloads. On-demand syncs leave the next scheduled run unchanged.


## Container publishing

CI runs on pushes to main, release tags matching `v*.*.*`, pull requests and
manual runs from **Actions → CI**. Every pull request builds the proposed merge.
Same-repository PRs publish an unsigned test image as soon as the build succeeds.
For example, pull the latest build of PR #42 with

```sh
docker pull ghcr.io/mkosmo/encampment-manager:pr-42
```

Fork and Dependabot PRs and manual CI runs build and scan locally on the runner.
PRs never update `latest` or deploy. After the Ruby and JavaScript scans,
lint, tests and system tests pass, pushes to main and version tags publish
to `ghcr.io/mkosmo/encampment-manager`. Cosign signs the published digest
only after it passes the container scan.

Main updates `main` and `latest`. A stable release such as `v1.2.3` updates
`1.2.3` and `1.2`. Both publish a short `sha-...` tag and the full Git commit
SHA for manual deployments.

### Security checks

CI and manual Deploy run the same source checks. This repo uses CodeQL
advanced setup. Disable GitHub CodeQL default setup if enabled.
Reports appear under **Security → Code scanning**.

- CodeQL scans Ruby, JavaScript/TypeScript and GitHub Actions. Results with
  a security severity score of 7.0 or higher block deployment.
- Brakeman reports Rails warnings as SARIF. It measures confidence, so
  all warnings still block deployment. Bundler Audit also checks gems.
- Trivy checks dependencies, configuration and secrets in the checkout
  (trivy-filesystem) and OS and library packages in the final image
  (trivy-container). High and Critical secrets and misconfigurations block
  deployment. High and Critical package vulnerabilities block only when
  Trivy lists a fixed version. GitHub Security receives all findings,
  including unfixed vulnerabilities and lower severities.

Scans evaluate the full revision, including existing findings. Scan and
upload errors fail the job. Published images are scanned by GHCR digest
and unpublished builds by local Docker image ID.

A failed scan can leave an unsigned image in GHCR, including under `latest`.
Automatic deployment depends on a successful signed build. Manual Deploy
also rescans the verified digest before accessing the production environment.
When updating Trivy, update both the release URL and its SHA-256 checksum
in `.github/actions/trivy/action.yml`.

## GitHub production deployments

When Kamal reports an outdated proxy, wait for the main image to be signed.
In Actions → Deploy → Run workflow, select main and check the proxy upgrade
option. Leave KAMAL_SETUP false. This briefly interrupts traffic before
deploying the verified release. Leave the option off for routine deployments.

Every push to `main` automatically deploys its full commit SHA to production after
all checks, publishing, container scanning and signing succeed. CI queues pushes to main
through the entire deployment so they cannot overwrite each other's image
mid-deploy. Production jobs also share a lock with manual deployments.
Version tags publish images for manual deployment only.

### One-time setup

1. Use an amd64 Linux host with Docker and a dedicated SSH account with
   Docker access. Treat this key as administrator access. Point the public
   DNS name at the host. Make TCP 80 and 443 reachable for kamal-proxy and
   allow the runner to reach SSH. Keep PostgreSQL private.
2. Generate a dedicated Ed25519 deploy key on a trusted workstation.
   Install its public key on that account, for example with the
   `restrict` option in `authorized_keys` to disable forwarding and PTYs.
   Test key login before disabling password login. Keep separate recovery
   access through the provider console.
3. From the trusted server console, read `/etc/ssh/ssh_host_ed25519_key.pub`.
   Put the **server** public key in the known-hosts entry below. The runner
   checks the key before sending credentials. Do not trust an unverified
   key scan from the deployment job.
4. Under **Settings → Environments → production**, allow the branch `main`
   under deployment branches and tags. Keep the `v*.*.*` tag rule for manual
   releases. Protect main and release tags from unauthorized changes.
   Required reviewers will pause each deployment for approval.

Set these **environment variables** in GitHub.

| Variable | Value |
| --- | --- |
| `APP_HOST` | Public DNS name without scheme or path |
| `KAMAL_HOST` | Optional SSH hostname or IPv4 address, defaults to APP_HOST |
| `KAMAL_SSH_USER` | SSH account with Docker access |
| `KAMAL_SSH_PORT` | Optional, defaults to 22 |
| `KAMAL_SETUP` | Set to `true` for the first deployment on a fresh host, then `false` |

Set these **environment secrets** in the same environment.

| Secret | Value |
| --- | --- |
| `SSH_PRIVATE_KEY` | Complete dedicated OpenSSH private key with line breaks, usable noninteractively |
| `SSH_KNOWN_HOSTS` | Verified entry such as `deploy.example.org ssh-ed25519 AAAA…` matching KAMAL_HOST. Use `[deploy.example.org]:2222 ssh-ed25519 AAAA…` for a custom port |
| `RAILS_MASTER_KEY` | Key for the committed Rails credentials, including Active Record Encryption keys |
| `POSTGRES_PASSWORD` | PostgreSQL administrator password for setup only |
| `ENCAMPMENT_MANAGER_DATABASE_PASSWORD` | Separate, persistent Rails database password |

GitHub supplies the short-lived GHCR pull token. Grant this repository
Actions read access to the GHCR package. Keep both database passwords in a
separate secure backup. Never put credentials in Git or issue comments.

### Release

Merge or push to `main`. Watch **Actions → CI → Deploy to production** and
the **production** deployment history. Kamal pulls the image tagged with the full
commit SHA over SSH so each commit gets its own asset manifest. Its
pre-deploy hook stops deployment if the server's image does not match
the signed digest from that run. The job checks HTTPS `/up` after switching traffic.
After the first successful setup, set `KAMAL_SETUP=false` for normal deploys.
If the final HTTPS check fails, inspect the live version before retrying.
The check does not automatically roll back a release.

### Redeploy a published release from GitHub Actions

The **Deploy** workflow accepts both a CI call and a manual dispatch.
Choose main to redeploy the signed image for the current main commit, or select a stable, alpha
or beta tag to deploy its published commit. For example, run one of

```sh
gh workflow run deploy.yml --ref main
gh workflow run deploy.yml --ref v1.2.3-alpha.0
gh run list --workflow deploy.yml --limit 5
```

GitHub runs the workflow at the selected ref. Wait for the corresponding
CI run to finish before redeploying. Other branches are rejected.
Leave `KAMAL_SETUP=false` for normal redeployments.

Manual dispatch skips builds and publishing. It resolves the image in GHCR
and verifies its Cosign signature against the publishing workflow, ref and commit. If the image is missing or
no longer carries that release signature, deployment stops. Both paths
check the pulled digest on the server and share the production lock.
Before redeploying an older version, check database compatibility.

## Manual single-host production with Kamal

Use the Linux dev container or a Linux deploy machine with SSH and the project
bundle installed. Kamal runs the Rails image behind kamal-proxy on an amd64
host. The web and jobs containers share the release image, application secrets,
database configuration and storage volume. Only web receives proxy traffic. The private PostgreSQL 19 accessory owns the
`encampment_manager_postgres` volume. Uploads use `encampment_manager_storage`.

1. Point the public hostname at the server. Allow inbound TCP 80 and 443 for
   the proxy and certificate issuance. Restrict SSH to deployment clients.
   Use SSH keys. The SSH user needs Docker access and permission to bootstrap
   Docker if it is missing. Keep port 5432 private.
2. Make sure `config/master.key` on the deploy machine decrypts the published
   `config/credentials.yml.enc`. The credentials must include Active Record
   Encryption keys before the first seed. See the CAPWATCH setup above.
3. Set the following in the deploy shell. Substitute your hostname and SSH
   details. Omit `KAMAL_HOST` if SSH uses the public hostname.

```sh
export APP_HOST=encampment.example.org
export KAMAL_HOST=192.0.2.10
export KAMAL_SSH_USER=root
```

Load these three environment variables from your secret store before running
Kamal. Generate the two database passwords separately once (for example with
`openssl rand -hex 32`) and retain them for subsequent deploys.

| Variable | Purpose |
| --- | --- |
| `KAMAL_REGISTRY_PASSWORD` | GHCR pull token for the configured registry username |
| `POSTGRES_PASSWORD` | PostgreSQL administrator password, supplied only to the database |
| `ENCAMPMENT_MANAGER_DATABASE_PASSWORD` | Password for the Rails database owner |

### First deployment

Wait for CI to publish the commit containing the Dockerfile service label.
From a checkout of that commit run the following in Bash.

```bash
: "${KAMAL_REGISTRY_PASSWORD:?missing}" "${POSTGRES_PASSWORD:?missing}" "${ENCAMPMENT_MANAGER_DATABASE_PASSWORD:?missing}"
bin/kamal setup --skip-push --version "$(git rev-parse HEAD)"
curl -fsS "https://$APP_HOST/up"
bin/kamal app details
bin/kamal accessory details db
```

The PostgreSQL image runs `config/deploy/init.sql` only on an empty volume.
It creates a non-superuser role and the primary, cache, queue and cable
databases. The web entrypoint waits for PostgreSQL and runs `db:prepare`.
Kamal waits for the first healthy web container before booting the jobs role.
The normal deploy creates both roles. No separate setup or new secrets are needed.
Use `bin/kamal logs` for web and `bin/kamal jobs-logs` for Solid Queue. Check
Mission Control for the worker, dispatcher and recurring scheduler after deployment.
When rolling back across the container split, use a release with the jobs role
or stop the standalone jobs container before re-enabling the Puma plugin.

CAPWATCH stays disabled until configured through `bin/kamal console`.
The console runs remotely, so local CAPWATCH environment variables are
not forwarded automatically. Use the existing Settings model with credentials
entered via a hidden prompt, keeping passwords out of console history.

### Updates and recovery

For each published revision, from the corresponding checkout run
`bin/kamal deploy --skip-push --version "$(git rev-parse HEAD)"`.
Use `bin/kamal app containers` to identify a retained container version and
`bin/kamal rollback VERSION` to restore it
only if it is compatible with the current schema. An application rollback
does not reverse migrations or restore data.

Back up all four databases and uploaded files off-host, protect the encryption
keys separately, and test restoration before collecting live data.
Changing password variables alone does not rotate an initialized PostgreSQL
role. Coordinate database password changes with the application credentials.

## Live dashboard performance

Kamal runs two Puma workers with five request threads each in web. The separate jobs
container runs one Solid Queue worker process with three threads.
Accountability, attendance checks and both command displays receive event-wide notifications.
My Flight / My Squadron listens for updates to its selected organization or assigned roots and
for event-wide roster and check changes. Notifications contain no attendee details.

Automatic refreshes during bursts are spaced at least 2.5 seconds apart. Visible dashboards
poll roughly every minute while connected and every 15 seconds without a live connection.
Returning to a tab triggers a refresh. Rosters send up to 350 row fingerprints per background
request. The server recomputes scope, order and totals, and sends placeholders for unchanged
rows. Command roster counts use a two-second shared cache keyed by event, arrival window
and roster update time. User-specific controls and rendered pages stay outside this cache.

### Checking production load

Open **Admin → Performance** with an MFA-enrolled global sysop account.
Filter the last 15 minutes, hour, six hours or day by worker or controller action.
Click an action or process to isolate it. The view refreshes every minute while visible.
Total time sums request durations across concurrent requests, so it can exceed wall time.
The monitor stores counts of response durations in tenths of a millisecond in each
action summary. The report merges these counts and uses the nearest rank for p50,
p90, p95 and p99. Each request has equal weight. Time filters use sample completion
times. A dash means the selection includes samples without complete histograms.
The trend chart calculates each percentile independently within each interval.
Tap the chart or use the slider to inspect the time, request count and all four
percentiles. Gaps mark intervals without complete coverage.
Memory and database waits are snapshots taken when a worker reports.

The production monitor writes one aggregate per active worker roughly every minute.
An idle worker reports when its next request finishes. The dashboard excludes its own
requests and shows the latest sample time. No past logs are imported. An hourly Solid
Queue task removes samples older than 24 hours. Use Mission Control for job activity.


From a configured Kamal workstation, inspect recent per-process request summaries with

```sh
bin/kamal app logs -r web --lines 1000 | grep web_performance
```

Each worker logs its summary when a request completes at least 60 seconds after the previous
summary. Compare request counts, p95 and maximum milliseconds, average database time and
server errors per controller action during a scan rush. The DB waiting count is an instantaneous
sample of the primary connection pool. RSS includes shared pages. For total container usage,
run `docker stats --no-stream` on the host and check web, jobs and PostgreSQL, including
during a rolling deploy when two app versions can overlap. Request summaries exclude background
jobs and WebSocket traffic. To reduce web memory pressure, set WEB_CONCURRENCY to 0 for
single-process Puma and redeploy.
