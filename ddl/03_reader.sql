-- Пункт 5. Ручной режим чтения. Устанавливается администратором после обеих схем.
BEGIN;
DO $$
DECLARE
    marker constant text := 'Учебная роль чтения oil-gas-reserves-db';
    reader constant text := 'oil_gas_reserves_reader';
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = reader) THEN
        CREATE ROLE oil_gas_reserves_reader NOLOGIN;
        EXECUTE format('COMMENT ON ROLE %I IS %L', reader, marker);
    ELSIF EXISTS (
        SELECT 1 FROM pg_roles r
        WHERE r.rolname = reader AND (
            shobj_description(r.oid, 'pg_authid') IS DISTINCT FROM marker
            OR r.rolsuper OR r.rolcanlogin OR r.rolcreaterole OR r.rolcreatedb
            OR r.rolreplication OR r.rolbypassrls
            OR EXISTS (SELECT 1 FROM pg_auth_members m WHERE m.member = r.oid)
        )
    ) THEN
        RAISE EXCEPTION 'Имя % занято другой ролью или её права изменились', reader;
    END IF;
END;
$$;

GRANT USAGE ON SCHEMA reserves, normalization TO oil_gas_reserves_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA reserves, normalization TO oil_gas_reserves_reader;

-- Учитываем также права, полученные через PUBLIC.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_class t
        WHERE t.relnamespace IN ('reserves'::regnamespace, 'normalization'::regnamespace)
          AND t.relkind IN ('r', 'v', 'p')
          AND (has_table_privilege('oil_gas_reserves_reader', t.oid, 'DELETE, TRUNCATE')
               OR has_any_column_privilege('oil_gas_reserves_reader', t.oid, 'UPDATE, INSERT'))
    ) THEN
        RAISE EXCEPTION 'Роль чтения имеет права записи. Проверьте права таблиц и PUBLIC';
    END IF;
END;
$$;
COMMIT;
