# Phase 1: ServiceNow setup

This guide covers the source side of the pipeline: a ServiceNow developer instance, a dedicated integration user, and the API calls used to verify access.

Replace `<INSTANCE>` with the name of your own instance (for example `dev123456`).

## 1. Get a Personal Developer Instance (PDI)

1. Sign in at **developer.servicenow.com**.
2. Choose **Request instance** and wait until the setup finishes.
3. Open **Manage instance** to see the URL, the `admin` user and the password. Save the password in a password manager right away.
4. Open the instance and sign in.

> PDIs hibernate after a period of inactivity and may be reclaimed. If a scenario suddenly fails with connection errors, check that the instance is online first.

![PDI online](screenshots/01-servicenow-pdi-online.png)

## 2. Check the data

Open the incident list (`/incident_list.do`). A new PDI comes with demo incidents. If the list shows fewer than expected, clear the default filter by clicking **All** in the breadcrumb.

In this project the instance holds 67 incidents.

![Incident list](screenshots/02-servicenow-incident-list.png)

## 3. Create the integration user

Automation should never run as `admin`. Create a dedicated account:

1. Go to **User Administration → Users → New**.
2. Fill in:
   - **User ID:** `svc_make_integration`
   - **First name / Last name:** `Make` / `Integration`
   - **Identity type:** `Machine`
   - **Internal Integration User:** checked
   - **Password needs reset:** unchecked
3. Submit, reopen the record, and use **Set Password** to define a strong password. Store it in a password manager.

![Integration user](screenshots/03-servicenow-integration-user.png)

## 4. Assign the minimum role

A new user cannot read anything until it has a role.

1. Open the user, go to the **Roles** tab and click **Edit**.
2. Add `itil`, which grants read access to the `incident` table.
3. Save.

![Roles](screenshots/04-servicenow-integration-roles.png)

## 5. Test the Table API

The Table API exposes every table at `/api/now/table/<table_name>`. Use `curl.exe` (not `curl`, which is an alias in PowerShell) and keep the password out of the command by reading it into a variable first:

```powershell
$pass  = Read-Host "Password svc_make_integration" -AsSecureString
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($pass))

curl.exe -u "svc_make_integration:$plain" -H "Accept: application/json" "https://<INSTANCE>.service-now.com/api/now/table/incident?sysparm_limit=3&sysparm_fields=sys_id,number,short_description,state,priority,sys_updated_on"
```

A working call returns a JSON object with a `result` list. Common failures:

| Response | Meaning |
|---|---|
| `User is not authenticated` | Wrong or empty password |
| `Insufficient rights` or an empty list | The user is missing the `itil` role |

![API test](screenshots/05-servicenow-api-test.png)

## 6. Test the incremental filter

The pipeline relies on asking only for records changed after a given date.

First, a test with a fixed date:

```powershell
curl.exe -u "svc_make_integration:$plain" -H "Accept: application/json" "https://<INSTANCE>.service-now.com/api/now/table/incident?sysparm_query=sys_updated_on>2026-01-01^ORDERBYsys_updated_on&sysparm_limit=3&sysparm_fields=number,sys_updated_on"
```

![Fixed-date filter](screenshots/06-servicenow-incremental-filter.png)

Then the filter as the final scenario uses it: from the date of the last synchronized record, with `>=`. Spaces in the date are encoded as `%20`.

```powershell
curl.exe -u "svc_make_integration:$plain" -H "Accept: application/json" "https://<INSTANCE>.service-now.com/api/now/table/incident?sysparm_query=sys_updated_on>=2026-12-19%2023:29:03^ORDERBYsys_updated_on&sysparm_limit=3&sysparm_fields=number,sys_updated_on"
```

It returns only the latest record, which is exactly what the Make scenario fetches on a rerun.

![Filter from last update](screenshots/06b-servicenow-incremental-filter-lastupdate.png)

When finished, remove the password from memory:

```powershell
Remove-Variable pass, plain
```

## Notes

- The password is never written in a command line, a file or a screenshot.
- Timestamps in API responses are in UTC.
- `sysparm_exclude_reference_link=true` (used later in Make) returns reference fields as plain values instead of objects with links.
