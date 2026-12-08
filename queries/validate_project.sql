-- Итоговые проверки после загрузки большого набора, установки функции и сборки витрины.
-- Пробные изменения откатываются.
BEGIN;

DO $$
DECLARE
  released_version bigint;
  draft_version bigint;
  north_id bigint;
  violated_constraint text;
BEGIN
  IF (SELECT count(*) FROM coursework.reserve_snapshot) < 1000 THEN
    RAISE EXCEPTION 'В рабочей таблице запасов меньше 1000 строк';
  END IF;

  SELECT id INTO STRICT released_version FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31' AND version_no = 2 AND status = 'APPROVED';
  SELECT id INTO STRICT draft_version FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31' AND version_no = 3 AND status = 'DRAFT';
  SELECT id INTO STRICT north_id FROM coursework.field WHERE code = 'NORTH';

  INSERT INTO source.assessment_expected_position
    (version_id, field_id, object_no, commodity_id, category_id, metric_id)
  SELECT draft_version, field_id, object_no, commodity_id, category_id, metric_id
  FROM coursework.reserve_snapshot WHERE version_id = released_version;

  INSERT INTO coursework.reserve_snapshot
    (version_id, field_id, object_no, commodity_id, category_id, metric_id, quantity)
  SELECT draft_version, field_id, object_no, commodity_id, category_id, metric_id, quantity
  FROM coursework.reserve_snapshot
  WHERE version_id = released_version AND field_id = north_id;

  BEGIN
    UPDATE coursework.assessment_version
    SET status = 'APPROVED', document_ref = 'Пробный протокол', approved_on = DATE '2026-04-01'
    WHERE id = draft_version;
    RAISE EXCEPTION 'Неполный выпуск ошибочно утверждён';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS violated_constraint = CONSTRAINT_NAME;
    IF violated_constraint IS DISTINCT FROM 'assessment_expected_positions_match' THEN
      RAISE;
    END IF;
  END;

  IF (SELECT max(version_no) FROM coursework.assessment_version
      WHERE as_of_date = DATE '2025-12-31' AND status = 'APPROVED') <> 2 THEN
    RAISE EXCEPTION 'Неполный выпуск заменил предыдущую утверждённую версию';
  END IF;

  BEGIN
    UPDATE coursework.commodity
    SET unit_id = (SELECT id FROM coursework.unit WHERE code = 'thousand_m3')
    WHERE code = 'OIL';
    RAISE EXCEPTION 'Каноническая единица нефти ошибочно изменена';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS violated_constraint = CONSTRAINT_NAME;
    IF violated_constraint IS DISTINCT FROM 'canonical_unit_immutable' THEN
      RAISE;
    END IF;
  END;

  IF coursework.reserve_change_percent(11200, 11300) IS DISTINCT FROM 0.89
    OR coursework.reserve_change_percent(100, 0) IS DISTINCT FROM -100
    OR coursework.reserve_change_percent(0, 100) IS NOT NULL
    OR coursework.reserve_change_percent(NULL, 100) IS NOT NULL
    OR coursework.reserve_change_percent(100, 'NaN') IS NOT NULL
  THEN
    RAISE EXCEPTION 'Ошибка проверки процентного изменения';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM coursework_mart.fact_remaining_reserves f24
    JOIN coursework_mart.dim_counting_object d24 ON d24.object_key = f24.object_key
    JOIN coursework_mart.dim_counting_object d25 USING (field_id, object_no)
    JOIN coursework_mart.fact_remaining_reserves f25
      ON f25.object_key = d25.object_key AND f25.commodity_id = f24.commodity_id
    JOIN coursework_mart.dim_commodity c ON c.commodity_id = f24.commodity_id
    WHERE d24.field_code = 'NORTH' AND d24.object_code = 'N1' AND c.code = 'OIL'
      AND f24.report_date = DATE '2024-12-31' AND f25.report_date = DATE '2025-12-31'
      AND f24.remaining_quantity = 8200 AND f25.remaining_quantity = 8400
      AND d24.geo_unit_numbers = ARRAY[1] AND d25.geo_unit_numbers = ARRAY[1, 2]
      AND d24.valid_to = d25.valid_from AND d24.object_key <> d25.object_key
  ) THEN
    RAISE EXCEPTION 'Исторические факты N1 не связаны с надлежащими версиями состава';
  END IF;

  IF EXISTS (
    WITH latest AS (
      SELECT DISTINCT ON (as_of_date) id, as_of_date, version_no
      FROM coursework.assessment_version WHERE status = 'APPROVED'
      ORDER BY as_of_date, version_no DESC
    ), expected AS (
      SELECT v.as_of_date, s.field_id, s.object_no, s.commodity_id, v.version_no, sum(s.quantity)
      FROM latest v JOIN coursework.reserve_snapshot s ON s.version_id = v.id
      JOIN coursework.reserve_metric m ON m.id = s.metric_id AND m.code = 'REC_REMAINING'
      GROUP BY v.as_of_date, s.field_id, s.object_no, s.commodity_id, v.version_no
    ), actual AS (
      SELECT f.report_date, d.field_id, d.object_no, f.commodity_id, f.source_version_no, f.remaining_quantity
      FROM coursework_mart.fact_remaining_reserves f
      JOIN coursework_mart.dim_counting_object d USING (object_key)
    )
    (SELECT * FROM expected EXCEPT ALL SELECT * FROM actual)
    UNION ALL
    (SELECT * FROM actual EXCEPT ALL SELECT * FROM expected)
  ) THEN
    RAISE EXCEPTION 'Факты витрины отличаются от последних утверждённых оценок';
  END IF;

  -- Дозагружаем недостающие позиции, чтобы проверка полноты пропустила выпуск к проверке дат.
  INSERT INTO coursework.reserve_snapshot
    (version_id, field_id, object_no, commodity_id, category_id, metric_id, quantity)
  SELECT draft_version, field_id, object_no, commodity_id, category_id, metric_id, quantity
  FROM coursework.reserve_snapshot
  WHERE version_id = released_version AND field_id <> north_id;

  BEGIN
    UPDATE coursework.assessment_version
    SET status = 'APPROVED', document_ref = 'Пробный протокол', approved_on = as_of_date - 1
    WHERE id = draft_version;
    RAISE EXCEPTION 'Выпуск ошибочно утверждён раньше даты состояния запасов';
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS violated_constraint = CONSTRAINT_NAME;
    IF violated_constraint IS DISTINCT FROM 'assessment_version_approval_not_before_as_of' THEN
      RAISE;
    END IF;
  END;

  UPDATE coursework.assessment_version
  SET status = 'APPROVED', document_ref = 'Пробный протокол', approved_on = as_of_date
  WHERE id = draft_version;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Тестовый выпуск с совпадающими датами не утверждён';
  END IF;
END;
$$;

ROLLBACK;
