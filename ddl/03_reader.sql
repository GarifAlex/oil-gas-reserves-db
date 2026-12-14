-- Пункт 5. Ручной режим чтения. Устанавливается администратором после обеих схем.
BEGIN;
SET LOCAL search_path = pg_catalog, pg_temp;

-- Создаём роль один раз. При повторном запуске проверяем её происхождение и права.
DO $$
DECLARE
    marker constant text := 'Учебная роль чтения oil-gas-reserves-db';
    r record;
BEGIN
    SELECT * INTO r FROM pg_roles WHERE rolname = 'oil_gas_reserves_reader';
    IF NOT FOUND THEN
        CREATE ROLE oil_gas_reserves_reader NOLOGIN;
        EXECUTE format('COMMENT ON ROLE oil_gas_reserves_reader IS %L', marker);
    ELSIF shobj_description(r.oid, 'pg_authid') IS DISTINCT FROM marker
       OR r.rolsuper OR r.rolcanlogin OR r.rolcreaterole OR r.rolcreatedb
       OR r.rolreplication OR r.rolbypassrls
       OR EXISTS (SELECT 1 FROM pg_auth_members WHERE member = r.oid) THEN
        RAISE EXCEPTION 'Имя % занято другой ролью или её права изменились', r.rolname;
    END IF;

    -- Разрешаем доступ к схемам и чтение существующих таблиц и представлений.
    GRANT USAGE ON SCHEMA reserves, normalization TO oil_gas_reserves_reader;
    GRANT SELECT ON ALL TABLES IN SCHEMA reserves, normalization TO oil_gas_reserves_reader;

    -- Учитываем также права, полученные через PUBLIC.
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
