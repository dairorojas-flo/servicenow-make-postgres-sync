-- =====================================================================
-- Modulo 1 de Make: fecha de la ultima sincronizacion
-- Con la tabla vacia devuelve 1970-01-01 y se carga todo.
-- El modulo HTTP la usa en: sysparm_query = sys_updated_on>={{1.last_sync}}^ORDERBYsys_updated_on
-- =====================================================================
SELECT COALESCE(MAX(sys_updated_on), '1970-01-01')::text AS last_sync
FROM sn_incidents;