#!/bin/sh
# Provision only the application login; schema.sql and data.sql remain in API startup.
set -eu
: "${APP_DB_PASSWORD:?APP_DB_PASSWORD must be injected from Secrets Manager}"
: "${PGPASSWORD:?PGPASSWORD must be injected from the RDS owner secret}"

psql -X --set=ON_ERROR_STOP=1 --set=app_password="$APP_DB_PASSWORD" <<'SQL'
SELECT format('CREATE ROLE smartway_app LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'smartway_app') \gexec
DO $check$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_roles WHERE rolname = 'smartway_app' AND rolcanlogin
      AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
  ) THEN
    RAISE EXCEPTION 'Existing smartway_app role has unexpected administrative attributes';
  END IF;
END
$check$;
GRANT CONNECT ON DATABASE smartway TO smartway_app;
GRANT USAGE, CREATE ON SCHEMA public TO smartway_app;
SELECT 'Application role ready; API will initialize its own tables and demo data.';
SQL

# Existing passwords are never reset here. Verify the injected app credential instead.
PGUSER=smartway_app PGPASSWORD="$APP_DB_PASSWORD" psql -X --set=ON_ERROR_STOP=1 <<'SQL'
DO $check$
BEGIN
  IF current_user <> 'smartway_app'
     OR NOT has_database_privilege(current_user, current_database(), 'CONNECT')
     OR NOT has_schema_privilege(current_user, 'public', 'USAGE')
     OR NOT has_schema_privilege(current_user, 'public', 'CREATE') THEN
    RAISE EXCEPTION 'Application login or schema permissions failed verification';
  END IF;
END
$check$;
SELECT 'Application password and schema privileges verified.';
SQL
