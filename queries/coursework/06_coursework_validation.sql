-- Проверки учебного набора. Все пробные записи откатываются.
BEGIN;

DO $$
DECLARE
  north_id bigint;
  released_version_id bigint;
  draft_version_id bigint;
  violated_constraint text;
BEGIN
  SELECT id INTO STRICT north_id FROM coursework.field WHERE code = 'NORTH';
  SELECT id INTO STRICT released_version_id FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31' AND version_no = 2 AND status = 'APPROVED';
  SELECT id INTO STRICT draft_version_id FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31' AND version_no = 3 AND status = 'DRAFT';

  IF (SELECT count(*) FROM coursework.reserve_snapshot WHERE version_id = released_version_id) <> 12 THEN
    RAISE EXCEPTION 'Неожиданное число строк в тестовом выпуске';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid
    WHERE c.relnamespace = 'coursework'::regnamespace AND c.relkind = 'r'
      AND a.attnum > 0 AND NOT a.attisdropped
      AND (obj_description(c.oid, 'pg_class') IS NULL OR col_description(c.oid, a.attnum) IS NULL)
  ) THEN
    RAISE EXCEPTION 'В словаре данных отсутствует комментарий таблицы или столбца';
  END IF;

  BEGIN
    UPDATE coursework.field SET code = '   ' WHERE id = north_id;
    RAISE EXCEPTION 'Пустой код месторождения ошибочно принят';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS violated_constraint = CONSTRAINT_NAME;
    IF violated_constraint IS DISTINCT FROM 'field_code_not_blank' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    UPDATE coursework.commodity SET name = '' WHERE code = 'OIL';
    RAISE EXCEPTION 'Пустое название сырья ошибочно принято';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS violated_constraint = CONSTRAINT_NAME;
    IF violated_constraint IS DISTINCT FROM 'commodity_name_not_blank' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    UPDATE coursework.assessment_version SET document_ref = '   ' WHERE id = draft_version_id;
    RAISE EXCEPTION 'Пустой реквизит документа ошибочно принят';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS violated_constraint = CONSTRAINT_NAME;
    IF violated_constraint IS DISTINCT FROM 'assessment_version_document_ref_not_blank' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    INSERT INTO coursework.counting_object_geo (field_id, object_no, geo_unit_no, valid_from)
    VALUES (north_id, 1, 1, DATE '2025-04-01');
    RAISE EXCEPTION 'Пересечение периодов ошибочно принято';
  EXCEPTION WHEN exclusion_violation THEN
    NULL;
  END;

  BEGIN
    INSERT INTO coursework.counting_object_geo (field_id, object_no, geo_unit_no, valid_from)
    SELECT id, 1, 2, DATE '2025-04-01' FROM coursework.field WHERE code = 'EAST';
    RAISE EXCEPTION 'Связь с геологической единицей другого месторождения ошибочно принята';
  EXCEPTION WHEN foreign_key_violation THEN
    NULL;
  END;

  BEGIN
    UPDATE coursework.assessment_version
    SET status = 'APPROVED', document_ref = 'Пробный протокол', approved_on = DATE '2026-04-01'
    WHERE id = draft_version_id;
    RAISE EXCEPTION 'Пустой выпуск ошибочно утверждён';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  BEGIN
    UPDATE coursework.assessment_version SET ptd_ref = NULL WHERE id = released_version_id;
    RAISE EXCEPTION 'Утверждённый выпуск ошибочно изменён';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  BEGIN
    DELETE FROM coursework.reserve_snapshot WHERE version_id = released_version_id;
    RAISE EXCEPTION 'Детализация утверждённого выпуска ошибочно удалена';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
END;
$$;

ROLLBACK;
