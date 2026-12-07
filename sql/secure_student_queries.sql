-- =====================================================================
-- openSenseMap Edu - Restricted database login for student queries
-- =====================================================================
-- Student SQL runs as "edu_query", which can only read sensor data.
-- PostgreSQL itself enforces this, however a query is written.
--
-- Run as a database superuser/owner, AFTER running schema.sql.
-- Safe to run more than once. Needs psql 14+.
--
--   export EDU_QUERY_PASSWORD='<a long random password>'
--   psql "<connection URL>" -f sql/secure_student_queries.sql
--
-- For Supabase (without psql): run the statements inside the BEGIN/COMMIT
-- block individually in the Supabase SQL Editor, replacing
-- :'query_password' with your actual password in single quotes.
--
-- The app needs the same password (EDU_QUERY_PASSWORD, see README).
-- =====================================================================
\set ON_ERROR_STOP on
\getenv query_password EDU_QUERY_PASSWORD
\if :{?query_password}
\else
  \warn 'Set the EDU_QUERY_PASSWORD environment variable first.'
  SELECT 1/0 AS "EDU_QUERY_PASSWORD is not set";
\endif

BEGIN;

SELECT 'CREATE ROLE edu_query LOGIN'
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'edu_query') \gexec

ALTER ROLE edu_query PASSWORD :'query_password';
-- student_data comes first, so "device" means the filtered view below.
ALTER ROLE edu_query SET search_path = student_data, public;
ALTER ROLE edu_query SET default_transaction_read_only = on;
ALTER ROLE edu_query SET statement_timeout = '10s';

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM edu_query;

-- Tables and views without personal data: readable directly.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['sensor', 'measurement', 'location', 'device_to_location',
                           'view_sensors', 'view_measurements', 'view_recent_measurements']
  LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('GRANT SELECT ON public.%I TO edu_query', t);
    END IF;
  END LOOP;
END $$;

-- Tables with personal or secret columns: readable through a view that
-- leaves those columns out.
CREATE SCHEMA IF NOT EXISTS student_data;
GRANT USAGE ON SCHEMA student_data TO edu_query;
DO $$
DECLARE t text; cols text;
BEGIN
  FOREACH t IN ARRAY ARRAY['device', 'view_devices']
  LOOP
    EXECUTE format('DROP VIEW IF EXISTS student_data.%I', t);
    SELECT string_agg(quote_ident(column_name), ', ' ORDER BY ordinal_position) INTO cols
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = t
      AND lower(column_name) NOT IN ('user_id', 'apikey', 'api_key', 'owner_name');
    IF cols IS NOT NULL THEN
      EXECUTE format('CREATE VIEW student_data.%I AS SELECT %s FROM public.%I', t, cols, t);
      EXECUTE format('GRANT SELECT ON student_data.%I TO edu_query', t);
    END IF;
  END LOOP;
END $$;

-- RLS policies: allow edu_query to SELECT from data tables.
-- (RLS must already be enabled on these tables - see schema.sql)
DROP POLICY IF EXISTS edu_query_select_device ON device;
CREATE POLICY edu_query_select_device
    ON device FOR SELECT TO edu_query USING (true);
DROP POLICY IF EXISTS edu_query_select_sensor ON sensor;
CREATE POLICY edu_query_select_sensor
    ON sensor FOR SELECT TO edu_query USING (true);
DROP POLICY IF EXISTS edu_query_select_measurement ON measurement;
CREATE POLICY edu_query_select_measurement
    ON measurement FOR SELECT TO edu_query USING (true);

-- Final check: abort if edu_query can still reach anything else, for
-- example through rights granted to PUBLIC.
DO $$
DECLARE leaks text;
BEGIN
  IF (SELECT rolsuper OR rolcreaterole OR rolbypassrls FROM pg_roles WHERE rolname = 'edu_query')
     OR EXISTS (SELECT 1 FROM pg_auth_members WHERE member = 'edu_query'::regrole) THEN
    RAISE EXCEPTION 'edu_query has elevated privileges';
  END IF;
  SELECT string_agg(c.relname, ', ') INTO leaks
  FROM pg_class c
  WHERE c.relnamespace = 'public'::regnamespace
    AND c.relkind IN ('r', 'v', 'm', 'p', 'f')
    AND has_any_column_privilege('edu_query', c.oid, 'SELECT')
    AND c.relname NOT IN ('sensor', 'measurement', 'location', 'device_to_location',
                          'view_sensors', 'view_measurements', 'view_recent_measurements',
                          'spatial_ref_sys', 'geometry_columns', 'geography_columns');
  IF leaks IS NOT NULL THEN
    RAISE EXCEPTION 'edu_query can still read: %', leaks;
  END IF;
END $$;

COMMIT;
