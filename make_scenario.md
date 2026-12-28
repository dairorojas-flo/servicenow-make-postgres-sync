# Phase 3: Make scenario

This guide builds the scenario that reads incidents from ServiceNow and loads them into PostgreSQL incrementally. It assumes the ServiceNow side ([servicenow_setup.md](servicenow_setup.md)) and the `sn_incidents` table ([sql/01_create_tables.sql](../sql/01_create_tables.sql)) already exist.

Replace `<INSTANCE>` with your ServiceNow instance name.

## Scenario layout

```
[1] PostgreSQL   →   [3] HTTP   →   [4] PostgreSQL
 last sync date      ServiceNow       bulk upsert
```

![Scenario overview](screenshots/12-make-scenario-overview.png)

## 1. Connect PostgreSQL

Create a PostgreSQL connection in Make with the host, database, user and password from your Neon project. The connection string contains the password: keep it out of the repository and out of screenshots.

## 2. Module 1: last synchronization date

Module **PostgreSQL → Execute a query (advanced)** with the query from [sql/03_incremental_state_query.sql](../sql/03_incremental_state_query.sql):

```sql
SELECT COALESCE(MAX(sys_updated_on), '1970-01-01')::text AS last_sync
FROM sn_incidents;
```

With an empty table it returns `1970-01-01`, so the first run loads everything.

## 3. Module 3: HTTP request to ServiceNow

Module **HTTP → Make a request**.

**Credentials.** Authentication type `Basic auth`. Create a new key:

| Field | Value |
|---|---|
| Username | `svc_make_integration` |
| Password | the integration user's password |
| Allowed service origins | `https://<INSTANCE>.service-now.com` |

Make only sends the credentials to the allowed origins. If this field is empty the credentials are never sent and ServiceNow answers `User is not authenticated`. The origin cannot be changed after the key is created, and it must contain no path, query or wildcard.

![HTTP configuration](screenshots/09-make-http-basic-auth-config.png)

**Request.**

| Setting | Value |
|---|---|
| URL | `https://<INSTANCE>.service-now.com/api/now/table/incident` |
| Method | `GET` |
| Header | `Accept: application/json` |
| Parse response | **No** |

**Query parameters.**

| Name | Value |
|---|---|
| `sysparm_limit` | `100` |
| `sysparm_fields` | `sys_id,number,short_description,description,category,priority,state,impact,urgency,opened_at,resolved_at,sys_updated_on` |
| `sysparm_exclude_reference_link` | `true` |
| `sysparm_query` | `sys_updated_on>={{1.last_sync}}^ORDERBYsys_updated_on` |

A successful run shows `Status Code: 200` and the JSON in `Data`. The header `x-total-count` tells how many records match the filter.

![HTTP output](screenshots/13-make-http-output.png)

## 4. Module 4: bulk upsert

Module **PostgreSQL → Execute a query (advanced)** with the query from [sql/02_upsert_example.sql](../sql/02_upsert_example.sql). It receives the raw JSON (`{{3.data}}`), splits it into rows with `jsonb_to_recordset`, and inserts or updates each one:

- `NULLIF(field, '')` turns empty strings into `NULL` before casting to `smallint` or `timestamp`.
- `ON CONFLICT (sys_id) DO UPDATE` updates existing incidents instead of duplicating them.
- The final `SELECT COUNT(*) AS upserted` reports how many rows were written.

Settings: *Continue the execution if the module returns no rows* = No, *Manage data within the shared transaction* = Yes.

![Upsert output](screenshots/14-make-upsert-output.png)

## 5. Test

1. Empty the table for a clean start: `TRUNCATE sn_incidents;`
2. **Run once.** All incidents are loaded (`upserted` equals the number of records in the instance).
3. Check in Neon: `SELECT count(*), min(sys_updated_on), max(sys_updated_on) FROM sn_incidents;`
4. **Run once** again. The module 1 date is now the latest in the table, and only the last record is returned: `upserted = 1`. That proves the sync is incremental.

## Costs on the Free plan

Each run uses 3 operations (one per module), regardless of how many incidents it carries. Leave the scenario inactive and use **Run once** while testing.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `401` / `User is not authenticated` | Empty *Allowed service origins*, wrong password, or credential not selected in the module |
| `403` / `Insufficient rights` | The integration user is missing the `itil` role |
| Cast error on `timestamp` or `smallint` | An empty value reached the query without `NULLIF` |
| Query fails with `{{3.data}}` | *Parse response* is set to Yes in the HTTP module |
| Fewer rows than expected | `sysparm_limit` too low, or the date filter excludes them |
