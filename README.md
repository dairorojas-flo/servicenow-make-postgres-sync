# ServiceNow → Make → PostgreSQL: incremental incident sync

An automated pipeline that reads incidents from a **ServiceNow** instance through its REST API, and keeps a **PostgreSQL** (Neon) table up to date using an **incremental** load orchestrated in **Make**.

The goal is a small but realistic data-integration case: secure API access, incremental extraction, idempotent loading, and documentation that another person can reproduce. An AI triage agent is planned as the next phase (see [Roadmap](#roadmap)).

## Architecture

```
ServiceNow (PDI)  ──REST / JSON──►  Make  ──SQL──►  PostgreSQL (Neon)
  Table API                      scenario            sn_incidents
```

![Make scenario overview](docs/screenshots/12-make-scenario-overview.png)

| Layer | Tool | Role |
|---|---|---|
| Source | ServiceNow Personal Developer Instance | Incident data, exposed through the Table API |
| Orchestration | Make (Free plan) | Schedules and chains the modules |
| Destination | PostgreSQL on Neon | Stores incidents, applies the upsert |

## How the incremental sync works

Each run of the scenario has three modules:

1. **PostgreSQL – last sync.** Reads the most recent `sys_updated_on` stored in `sn_incidents`. If the table is empty it returns `1970-01-01`, so the first run loads everything.
2. **HTTP – ServiceNow request.** Calls the Table API asking only for records updated on or after that date, ordered by update time:
   `sysparm_query=sys_updated_on>={{last_sync}}^ORDERBYsys_updated_on`
3. **PostgreSQL – bulk upsert.** Receives the whole JSON response and inserts or updates every record in one statement (`INSERT ... ON CONFLICT (sys_id) DO UPDATE`).

The first run loads all the incidents in the instance (67 at the time of testing). Later runs only re-read the latest change, so reruns are cheap and never create duplicates.

![Initial load in Neon](docs/screenshots/10-neon-incidents-loaded.png)

![Incremental rerun](docs/screenshots/11-make-incremental-rerun.png)

## Repository structure

```
├── README.md
├── sql/
│   ├── 01_create_tables.sql             # sn_incidents table and index
│   ├── 02_upsert_example.sql            # bulk upsert used by Make (module 4)
│   └── 03_incremental_state_query.sql   # last-sync query (module 1)
├── make/
│   └── scenario_blueprint.json          # exported Make scenario (sanitized)
└── docs/
    ├── servicenow_setup.md              # Phase 1: instance, integration user, API tests
    ├── make_scenario.md                 # Phase 3: credentials, modules, tests
    └── screenshots/
```

## Reproduce it

1. Follow [docs/servicenow_setup.md](docs/servicenow_setup.md) to get a ServiceNow PDI and a read-only integration user.
2. Run [sql/01_create_tables.sql](sql/01_create_tables.sql) in a PostgreSQL database (Neon free tier works).
3. Follow [docs/make_scenario.md](docs/make_scenario.md) to create the connections and import or rebuild the scenario.

The blueprint contains placeholders (`<INSTANCE>`, `<NEON_HOST>`, `<DB_USER>`). Replace them with your own values and recreate the two connections in Make.

## Design decisions

- **Dedicated integration user with least privilege.** `svc_make_integration` is a machine identity with the `itil` role, just enough to read incidents. The admin account is never used by automation.
- **Credential restricted to one origin.** The Make credential only sends the username and password to `https://<INSTANCE>.service-now.com`, so a modified URL cannot leak it elsewhere.
- **Bulk upsert instead of one operation per record.** The HTTP response is passed as text to PostgreSQL and split with `jsonb_to_recordset`. A run costs 3 Make operations regardless of the number of incidents, which matters on the Free plan.
- **`Parse response` set to No.** The upsert needs the raw JSON text; parsing it in Make would turn it into bundles and break the bulk approach.
- **`NULLIF(..., '')` before casting.** ServiceNow returns empty strings for empty dates and numbers (for example `resolved_at` on open incidents), which would fail a cast to `timestamp` or `smallint`.
- **`>=` instead of `>` in the date filter.** If two records share the same timestamp, `>` could skip one. The upsert makes rereading a record harmless.
- **Idempotent by design.** The primary key is ServiceNow's `sys_id`, so any run can be repeated safely.
- **No secrets in the repository.** Passwords and connection strings live in Make connections and a password manager; `.gitignore` excludes `.env` and credential files.

## Limitations and next steps

- **Pagination.** The scenario requests up to 100 records per run, enough for this dataset. For larger volumes it needs `sysparm_offset` paging.
- **Deletions.** Records deleted in ServiceNow are not removed from PostgreSQL.
- **Error handling.** Alerting on failed runs is not configured yet.
- **Scheduling.** The scenario is run manually to stay within the Free plan limits.
- **Time zones.** ServiceNow timestamps are stored as returned (UTC) in `timestamp` columns.

## Roadmap

- [x] Phase 1: ServiceNow instance, integration user, API tests
- [x] Phase 2: PostgreSQL schema
- [x] Phase 3: Make scenario with incremental sync
- [ ] Phase 4: **AI triage agent** (Claude). Classify each new incident, suggest priority and assignment group, summarize it, and flag low-confidence results for human review. Results go to a separate table so they can be compared with the original ServiceNow values.
- [ ] Phase 5 (optional): evaluation of the agent against a classical ML baseline

## License

MIT
