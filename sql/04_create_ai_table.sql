CREATE TABLE IF NOT EXISTS sn_incident_ai (
    sys_id               CHAR(32)     PRIMARY KEY REFERENCES sn_incidents(sys_id),
    ai_category          VARCHAR(40),
    ai_priority          SMALLINT,
    ai_assignment_group  VARCHAR(100),
    ai_summary           TEXT,
    ai_confidence        NUMERIC(3,2),
    needs_review         BOOLEAN      NOT NULL DEFAULT FALSE,
    ai_model             VARCHAR(60),
    processed_at         TIMESTAMP    NOT NULL DEFAULT now()
);