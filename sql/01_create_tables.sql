-- =====================================================================
-- ServiceNow -> PostgreSQL (Neon): tablas del ejercicio
-- Ejecutar en el SQL Editor de Neon (o en cualquier cliente PostgreSQL)
-- =====================================================================

-- Reinicio limpio (solo datos de prueba)
DROP TABLE IF EXISTS sn_incidents;

CREATE TABLE sn_incidents (
    sys_id             CHAR(32)     PRIMARY KEY,
    number             VARCHAR(20)  NOT NULL UNIQUE,
    short_description  TEXT,
    description        TEXT,
    category           VARCHAR(40),
    priority           SMALLINT,
    state              SMALLINT,
    impact             SMALLINT,
    urgency            SMALLINT,
    opened_at          TIMESTAMP,
    resolved_at        TIMESTAMP,
    sys_updated_on     TIMESTAMP    NOT NULL,
    loaded_at          TIMESTAMP    NOT NULL DEFAULT now()
);

-- Acelera la consulta de la sincronizacion incremental
CREATE INDEX idx_sn_incidents_updated ON sn_incidents (sys_updated_on);

COMMENT ON TABLE sn_incidents IS 'Incidencias de ServiceNow cargadas por Make (sync incremental por sys_updated_on)';