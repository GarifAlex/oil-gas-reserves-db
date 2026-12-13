-- Запуск администратором. Роль действует только до отката этой транзакции.
BEGIN;
SET LOCAL ROLE oil_gas_reserves_reader;

DO $$
DECLARE
    operation text;
BEGIN
    IF current_user <> 'oil_gas_reserves_reader' THEN
        RAISE EXCEPTION 'Роль чтения не включена';
    END IF;
    PERFORM count(*) FROM reserves.reserve_line;
    PERFORM remaining_geological, remaining_recoverable FROM reserves.reserve_balance LIMIT 1;
    PERFORM count(*) FROM normalization.check_result;

    -- Пустой отбор проверяет доступ без изменения строк. TRUNCATE проверяем по правам.
    FOREACH operation IN ARRAY ARRAY[
        'DELETE FROM reserves.reserve_line WHERE false',
        'UPDATE reserves.reserve_balance SET cumulative_production = 0 WHERE false',
        'DELETE FROM reserves.calc_object_composition WHERE false',
        'UPDATE reserves.reserve_line SET initial_geological = 0 WHERE false',
        'UPDATE reserves.calc_object_composition SET valid_to = NULL WHERE false',
        'INSERT INTO reserves.reserve_line (as_of_date) SELECT CURRENT_DATE WHERE false',
        'INSERT INTO reserves.calc_object_composition (valid_from) SELECT CURRENT_DATE WHERE false',
        'DELETE FROM normalization.demo_07_reserve_line_3nf WHERE false'
    ] LOOP
        BEGIN
            EXECUTE operation;
            RAISE EXCEPTION 'Операция ошибочно разрешена: %', operation;
        EXCEPTION WHEN insufficient_privilege THEN
            RAISE NOTICE 'Запрещено: %', operation;
        END;
    END LOOP;

    IF has_table_privilege('reserves.reserve_line', 'TRUNCATE')
       OR has_table_privilege('reserves.calc_object_composition', 'TRUNCATE') THEN
        RAISE EXCEPTION 'Разрешена очистка истории';
    END IF;
END;
$$;
ROLLBACK;
