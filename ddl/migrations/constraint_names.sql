-- Привести имена ограничений после перехода на начальные запасы к именам
-- чистой установки. Повторный запуск не меняет уже согласованные имена.
DO $$
DECLARE
    item record;
BEGIN
    SET LOCAL lock_timeout = '5s';

    -- При переименовании столбца прежнее имя NOT NULL может сохраниться.
    -- Если сервер не хранит NOT NULL в pg_constraint, выборка будет пустой.
    FOR item IN
        SELECT c.conrelid::regclass AS target, c.conname AS old_name,
               t.relname || '_' || a.attname || '_not_null' AS new_name
        FROM pg_constraint c
        JOIN pg_class t ON t.oid = c.conrelid
        JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
        WHERE c.conrelid IN ('reserves.reserve_line'::regclass, 'mart.fact_reserve'::regclass)
          AND c.contype = 'n'
          AND a.attname IN ('initial_geological', 'initial_recoverable')
          AND c.conname = t.relname || '_' || substr(a.attname, 9) || '_not_null'
    LOOP
        EXECUTE format('ALTER TABLE %s RENAME CONSTRAINT %I TO %I',
                       item.target, item.old_name, item.new_name);
    END LOOP;

    -- Два CHECK созданы в разном порядке при миграции и чистой установке.
    -- При чистой установке первое ограничение проверяет добычу.
    IF EXISTS (
        SELECT 1 FROM pg_constraint c
        JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY(c.conkey)
        WHERE c.conrelid = 'mart.fact_reserve'::regclass AND c.contype = 'c'
          AND c.conname = 'fact_reserve_check1' AND a.attname = 'cumulative_production'
    ) THEN
        ALTER TABLE mart.fact_reserve RENAME CONSTRAINT fact_reserve_check TO fact_reserve_check_tmp;
        ALTER TABLE mart.fact_reserve RENAME CONSTRAINT fact_reserve_check1 TO fact_reserve_check;
        ALTER TABLE mart.fact_reserve RENAME CONSTRAINT fact_reserve_check_tmp TO fact_reserve_check1;
    END IF;
END;
$$;
