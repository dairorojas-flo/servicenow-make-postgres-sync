-- =====================================================================
-- Modulo 4 de Make: upsert en bloque de incidencias en PostgreSQL
-- {{3.data}} lo sustituye Make por el JSON devuelto por ServiceNow
-- (el modulo HTTP debe tener "Parse response" en No)
-- =====================================================================
WITH payload AS (
    SELECT $json${{3.data}}$json$::jsonb AS j
),
src AS (
    SELECT x.*
    FROM payload,
         jsonb_to_recordset(payload.j -> 'result') AS x(
             sys_id            text,
             number            text,
             short_description text,
             description       text,
             category          text,
             priority          text,
             state             text,
             impact            text,
             urgency           text,
             opened_at         text,
             resolved_at       text,
             sys_updated_on    text
         )
),
up AS (
    INSERT INTO sn_incidents
        (sys_id, number, short_description, description, category, priority, state,
         impact, urgency, opened_at, resolved_at, sys_updated_on)
    SELECT sys_id,
           number,
           short_description,
           description,
           category,
           NULLIF(priority, '')::smallint,
           NULLIF(state, '')::smallint,
           NULLIF(impact, '')::smallint,
           NULLIF(urgency, '')::smallint,
           NULLIF(opened_at, '')::timestamp,
           NULLIF(resolved_at, '')::timestamp,
           sys_updated_on::timestamp
    FROM src
    ON CONFLICT (sys_id) DO UPDATE SET
        short_description = EXCLUDED.short_description,
        description       = EXCLUDED.description,
        category          = EXCLUDED.category,
        priority          = EXCLUDED.priority,
        state             = EXCLUDED.state,
        impact            = EXCLUDED.impact,
        urgency           = EXCLUDED.urgency,
        opened_at         = EXCLUDED.opened_at,
        resolved_at       = EXCLUDED.resolved_at,
        sys_updated_on    = EXCLUDED.sys_updated_on,
        loaded_at         = now()
    RETURNING 1
)
SELECT COUNT(*) AS upserted FROM up;