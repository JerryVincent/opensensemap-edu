-- =============================================================================
-- openSenseMap Educational Tool - Database Schema
-- =============================================================================
-- This file contains the complete database schema for the application.
-- Run this on a fresh PostgreSQL/Supabase database to set up all tables,
-- views, and indexes.
--
-- Note: The application uses spring.jpa.hibernate.ddl-auto=none, so this
-- schema must be applied manually before the app starts.
-- =============================================================================

-- =====================
-- 1. USERS
-- =====================
CREATE TABLE IF NOT EXISTS edu_user (
    id              BIGSERIAL       PRIMARY KEY,
    username        VARCHAR(50)     NOT NULL UNIQUE,
    email           VARCHAR(255)    NOT NULL UNIQUE,
    password_hash   VARCHAR(255)    NOT NULL,
    full_name       VARCHAR(100),
    role            VARCHAR(20)     DEFAULT 'STUDENT',
    created_at      TIMESTAMP       NOT NULL,
    updated_at      TIMESTAMP       NOT NULL,
    last_login      TIMESTAMP,
    is_active       BOOLEAN         DEFAULT true
);

-- =====================
-- 2. DEVICES (senseBoxes)
-- =====================
CREATE TABLE IF NOT EXISTS device (
    id                  VARCHAR(255)    PRIMARY KEY,
    name                VARCHAR(255)    NOT NULL,
    image               VARCHAR(255),
    website             VARCHAR(255),
    description         TEXT,
    tags                TEXT[],
    link                VARCHAR(255),
    use_auth            BOOLEAN,
    "apiKey"            VARCHAR(255),
    exposure            VARCHAR(255),           -- lowercase: indoor, outdoor, mobile, unknown
    status              VARCHAR(255)    DEFAULT 'INACTIVE',  -- lowercase: active, inactive, old
    model               VARCHAR(255),           -- e.g. custom, homeV2Wifi, homeEthernet
    "public"            BOOLEAN         DEFAULT false,
    created_at          TIMESTAMP       NOT NULL,
    updated_at          TIMESTAMP       NOT NULL,
    expires_at          DATE,
    latitude            DOUBLE PRECISION NOT NULL,
    longitude           DOUBLE PRECISION NOT NULL,
    user_id             VARCHAR(255)    NOT NULL,
    sensor_wiki_model   VARCHAR(255)
);

-- =====================
-- 3. SENSORS
-- =====================
CREATE TABLE IF NOT EXISTS sensor (
    id                      VARCHAR(255)    PRIMARY KEY,
    title                   VARCHAR(255),
    unit                    VARCHAR(255),
    sensor_type             VARCHAR(255),
    icon                    VARCHAR(255),
    status                  VARCHAR(255)    DEFAULT 'INACTIVE',
    created_at              TIMESTAMP       NOT NULL,
    updated_at              TIMESTAMP       NOT NULL,
    device_id               VARCHAR(255)    NOT NULL REFERENCES device(id),
    sensor_wiki_type        VARCHAR(255),
    sensor_wiki_phenomenon  VARCHAR(255),
    sensor_wiki_unit        VARCHAR(255),
    "lastMeasurement"       JSONB,
    data                    JSONB
);

-- =====================
-- 4. MEASUREMENTS
-- =====================
CREATE TABLE IF NOT EXISTS measurement (
    sensor_id   VARCHAR(255)                NOT NULL,
    time        TIMESTAMP(3) WITH TIME ZONE NOT NULL,
    value       DOUBLE PRECISION,
    location_id BIGINT,
    PRIMARY KEY (sensor_id, time)
);

CREATE INDEX IF NOT EXISTS idx_measurement_sensor_id ON measurement(sensor_id);
CREATE INDEX IF NOT EXISTS idx_measurement_time ON measurement(time);

-- =====================
-- 5. SCENARIOS & TASKS
-- =====================
CREATE TABLE IF NOT EXISTS scenario (
    id                      BIGSERIAL       PRIMARY KEY,
    title                   VARCHAR(255)    NOT NULL,
    description             TEXT            NOT NULL,
    story_context           TEXT,
    role                    VARCHAR(100),
    difficulty_level        INTEGER,
    learning_objectives     TEXT[],
    estimated_time_minutes  INTEGER,
    icon                    VARCHAR(50),
    created_at              TIMESTAMP       NOT NULL,
    updated_at              TIMESTAMP       NOT NULL,
    is_published            BOOLEAN         DEFAULT false,
    order_index             INTEGER         DEFAULT 0
);

CREATE TABLE IF NOT EXISTS task (
    id                          BIGSERIAL       PRIMARY KEY,
    scenario_id                 BIGINT          NOT NULL REFERENCES scenario(id),
    task_order                  INTEGER         NOT NULL,
    title                       VARCHAR(255)    NOT NULL,
    description                 TEXT            NOT NULL,
    hint                        TEXT,
    sql_concepts                TEXT[],
    expected_result_description TEXT,
    sample_solution             TEXT,
    validation_query            TEXT,
    points                      INTEGER         DEFAULT 10,
    created_at                  TIMESTAMP       NOT NULL
);

-- =====================
-- 6. QUERY SUBMISSIONS
-- =====================
CREATE TABLE IF NOT EXISTS query_submission (
    id                  BIGSERIAL       PRIMARY KEY,
    user_id             BIGINT          NOT NULL REFERENCES edu_user(id),
    task_id             BIGINT          NOT NULL REFERENCES task(id),
    query_text          TEXT            NOT NULL,
    submitted_at        TIMESTAMP       NOT NULL,
    execution_time_ms   INTEGER,
    rows_returned       INTEGER,
    was_successful      BOOLEAN,
    error_message       TEXT,
    is_correct          BOOLEAN,
    feedback            TEXT,
    attempt_number      INTEGER         DEFAULT 1
);

-- =====================
-- 7. USER PROGRESS
-- =====================
CREATE TABLE IF NOT EXISTS user_progress (
    id              BIGSERIAL       PRIMARY KEY,
    user_id         BIGINT          NOT NULL REFERENCES edu_user(id),
    scenario_id     BIGINT          NOT NULL REFERENCES scenario(id),
    tasks_completed INTEGER         DEFAULT 0,
    total_tasks     INTEGER,
    score           INTEGER         DEFAULT 0,
    status          VARCHAR(255)    DEFAULT 'IN_PROGRESS',
    started_at      TIMESTAMP       NOT NULL,
    completed_at    TIMESTAMP,
    last_activity   TIMESTAMP
);

-- =====================
-- 8. VIEWS
-- =====================

-- View: active devices with sensor count
CREATE OR REPLACE VIEW view_devices AS
SELECT
    id, name, exposure, status, latitude, longitude,
    model, description, image, created_at, updated_at,
    (SELECT count(*) FROM sensor s WHERE s.device_id = d.id) AS sensor_count
FROM device d
WHERE status = 'active';

-- View: sensors with device info
CREATE OR REPLACE VIEW view_sensors AS
SELECT
    s.id, s.title, s.unit, s.sensor_type, s.icon, s.device_id,
    d.name AS device_name,
    d.exposure AS device_exposure,
    d.latitude AS device_latitude,
    d.longitude AS device_longitude
FROM sensor s
JOIN device d ON s.device_id = d.id;

-- View: recent measurements (last 24 hours)
CREATE OR REPLACE VIEW view_recent_measurements AS
SELECT
    m.sensor_id, m.value, m.time,
    s.title AS sensor_title,
    s.unit AS sensor_unit,
    d.name AS device_name,
    d.latitude AS device_latitude,
    d.longitude AS device_longitude
FROM measurement m
JOIN sensor s ON m.sensor_id = s.id
JOIN device d ON s.device_id = d.id
WHERE m.time > NOW() - INTERVAL '24 hours';

-- Set security_invoker on all views so they respect RLS of the calling role
ALTER VIEW view_devices SET (security_invoker = on);
ALTER VIEW view_sensors SET (security_invoker = on);
ALTER VIEW view_recent_measurements SET (security_invoker = on);

-- =====================
-- 9. ROW LEVEL SECURITY
-- =====================
-- RLS is enabled on ALL tables. Data tables (device, sensor, measurement)
-- have SELECT policies for the edu_query role so student queries can read
-- them. App tables (edu_user, scenario, task, etc.) have no edu_query
-- policies, so edu_query cannot access them at all.

ALTER TABLE edu_user ENABLE ROW LEVEL SECURITY;
ALTER TABLE device ENABLE ROW LEVEL SECURITY;
ALTER TABLE sensor ENABLE ROW LEVEL SECURITY;
ALTER TABLE measurement ENABLE ROW LEVEL SECURITY;
ALTER TABLE scenario ENABLE ROW LEVEL SECURITY;
ALTER TABLE task ENABLE ROW LEVEL SECURITY;
ALTER TABLE query_submission ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_progress ENABLE ROW LEVEL SECURITY;

-- Allow edu_query to read sensor data tables
-- (DROP + CREATE instead of IF NOT EXISTS for PostgreSQL < 16 compatibility)
DROP POLICY IF EXISTS edu_query_select_device ON device;
CREATE POLICY edu_query_select_device
    ON device FOR SELECT TO edu_query USING (true);

DROP POLICY IF EXISTS edu_query_select_sensor ON sensor;
CREATE POLICY edu_query_select_sensor
    ON sensor FOR SELECT TO edu_query USING (true);

DROP POLICY IF EXISTS edu_query_select_measurement ON measurement;
CREATE POLICY edu_query_select_measurement
    ON measurement FOR SELECT TO edu_query USING (true);
