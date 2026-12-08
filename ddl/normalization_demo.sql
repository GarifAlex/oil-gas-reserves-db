-- Демонстрация до 3НФ. Рабочие таблицы используются только как источник.
-- Повторный запуск обновляет таблицы этого сценария в demo_norm.
BEGIN;
CREATE SCHEMA IF NOT EXISTS demo_norm;

CREATE TABLE IF NOT EXISTS demo_norm.sheet_0nf (
  as_of_date date NOT NULL,
  version_no integer NOT NULL,
  field_code text NOT NULL,
  field_name text NOT NULL,
  object_code text NOT NULL,
  object_name text NOT NULL,
  commodity_code text NOT NULL,
  commodity_name text NOT NULL,
  unit_code text NOT NULL,
  unit_name text NOT NULL,
  category_code text NOT NULL,
  metrics jsonb NOT NULL,
  document_ref text NOT NULL,
  approved_on date NOT NULL,
  ptd_ref text,
  PRIMARY KEY (as_of_date, version_no, field_code, object_code, commodity_code, category_code)
);

CREATE TABLE IF NOT EXISTS demo_norm.sheet_1nf (
  as_of_date date NOT NULL,
  version_no integer NOT NULL,
  field_code text NOT NULL,
  field_name text NOT NULL,
  object_code text NOT NULL,
  object_name text NOT NULL,
  commodity_code text NOT NULL,
  commodity_name text NOT NULL,
  unit_code text NOT NULL,
  unit_name text NOT NULL,
  category_code text NOT NULL,
  metric_code text NOT NULL,
  quantity numeric(22,6) NOT NULL,
  document_ref text NOT NULL,
  approved_on date NOT NULL,
  ptd_ref text,
  PRIMARY KEY (as_of_date, version_no, field_code, object_code, commodity_code, category_code, metric_code)
);

-- Выпуск, география, коды категории и показателя одинаковы в 2НФ и 3НФ.
CREATE TABLE IF NOT EXISTS demo_norm.release (
  as_of_date date,
  version_no integer,
  document_ref text,
  approved_on date,
  ptd_ref text,
  PRIMARY KEY (as_of_date, version_no)
);
CREATE TABLE IF NOT EXISTS demo_norm.field (
  field_code text PRIMARY KEY,
  field_name text NOT NULL
);
CREATE TABLE IF NOT EXISTS demo_norm.counting_object (
  field_code text REFERENCES demo_norm.field,
  object_code text,
  object_name text NOT NULL,
  PRIMARY KEY (field_code, object_code)
);
CREATE TABLE IF NOT EXISTS demo_norm.category (
  category_code text PRIMARY KEY
);
CREATE TABLE IF NOT EXISTS demo_norm.metric (
  metric_code text PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS demo_norm.commodity_2nf (
  commodity_code text PRIMARY KEY,
  commodity_name text NOT NULL,
  unit_code text NOT NULL,
  unit_name text NOT NULL
);
CREATE TABLE IF NOT EXISTS demo_norm.position_2nf (
  as_of_date date,
  version_no integer,
  field_code text,
  object_code text,
  commodity_code text REFERENCES demo_norm.commodity_2nf,
  category_code text REFERENCES demo_norm.category,
  metric_code text REFERENCES demo_norm.metric,
  quantity numeric(22,6) NOT NULL,
  PRIMARY KEY (as_of_date, version_no, field_code, object_code, commodity_code, category_code, metric_code),
  FOREIGN KEY (as_of_date, version_no) REFERENCES demo_norm.release,
  FOREIGN KEY (field_code, object_code) REFERENCES demo_norm.counting_object
);

CREATE TABLE IF NOT EXISTS demo_norm.unit_3nf (
  unit_code text PRIMARY KEY,
  unit_name text NOT NULL
);
CREATE TABLE IF NOT EXISTS demo_norm.commodity_3nf (
  commodity_code text PRIMARY KEY,
  commodity_name text NOT NULL,
  unit_code text NOT NULL REFERENCES demo_norm.unit_3nf
);
CREATE TABLE IF NOT EXISTS demo_norm.position_3nf (
  as_of_date date,
  version_no integer,
  field_code text,
  object_code text,
  commodity_code text REFERENCES demo_norm.commodity_3nf,
  category_code text REFERENCES demo_norm.category,
  metric_code text REFERENCES demo_norm.metric,
  quantity numeric(22,6) NOT NULL,
  PRIMARY KEY (as_of_date, version_no, field_code, object_code, commodity_code, category_code, metric_code),
  FOREIGN KEY (as_of_date, version_no) REFERENCES demo_norm.release,
  FOREIGN KEY (field_code, object_code) REFERENCES demo_norm.counting_object
);

TRUNCATE demo_norm.sheet_0nf, demo_norm.sheet_1nf,
         demo_norm.position_2nf, demo_norm.position_3nf, demo_norm.commodity_2nf,
         demo_norm.commodity_3nf, demo_norm.unit_3nf, demo_norm.release, demo_norm.field,
         demo_norm.counting_object, demo_norm.category, demo_norm.metric;

-- Две строки исходной ведомости и по три показателя в каждой позиции.
INSERT INTO demo_norm.sheet_0nf
SELECT v.as_of_date, v.version_no, f.code, f.name, o.code, o.name, c.code, c.name,
       u.code, u.name, rc.code,
       jsonb_agg(jsonb_build_object('metric_code', m.code, 'quantity', s.quantity) ORDER BY m.code),
       v.document_ref, v.approved_on, v.ptd_ref
FROM coursework.reserve_snapshot AS s
JOIN coursework.assessment_version AS v ON v.id = s.version_id
JOIN coursework.field AS f ON f.id = s.field_id
JOIN coursework.counting_object AS o ON (o.field_id, o.object_no) = (s.field_id, s.object_no)
JOIN coursework.commodity AS c ON c.id = s.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_category AS rc ON rc.id = s.category_id
JOIN coursework.reserve_metric AS m ON m.id = s.metric_id
WHERE v.as_of_date = DATE '2025-12-31'
  AND v.version_no = 2
  AND v.status = 'APPROVED'
  AND f.code = 'NORTH'
  AND o.code IN ('N1', 'N2')
  AND c.code = 'OIL'
  AND u.code = 't'
GROUP BY v.id, f.id, o.code, o.name, c.id, u.id, rc.id;

INSERT INTO demo_norm.sheet_1nf
SELECT w.as_of_date, w.version_no, w.field_code, w.field_name, w.object_code, w.object_name,
       w.commodity_code, w.commodity_name, w.unit_code, w.unit_name, w.category_code,
       m.metric_code, m.quantity, w.document_ref, w.approved_on, w.ptd_ref
FROM demo_norm.sheet_0nf AS w
CROSS JOIN LATERAL jsonb_to_recordset(w.metrics) AS m(metric_code text, quantity numeric(22,6));

INSERT INTO demo_norm.release
SELECT DISTINCT as_of_date, version_no, document_ref, approved_on, ptd_ref FROM demo_norm.sheet_1nf;
INSERT INTO demo_norm.field
SELECT DISTINCT field_code, field_name FROM demo_norm.sheet_1nf;
INSERT INTO demo_norm.counting_object
SELECT DISTINCT field_code, object_code, object_name FROM demo_norm.sheet_1nf;
INSERT INTO demo_norm.category
SELECT DISTINCT category_code FROM demo_norm.sheet_1nf;
INSERT INTO demo_norm.metric
SELECT DISTINCT metric_code FROM demo_norm.sheet_1nf;

INSERT INTO demo_norm.commodity_2nf
SELECT DISTINCT commodity_code, commodity_name, unit_code, unit_name FROM demo_norm.sheet_1nf;
-- В рабочей базе нефть и конденсат используют тонну. Добавляем реальную
-- карточку конденсата без позиций запасов, чтобы показать общую единицу.
INSERT INTO demo_norm.commodity_2nf
SELECT c.code, c.name, u.code, u.name
FROM coursework.commodity AS c
JOIN coursework.unit AS u ON u.id = c.unit_id
WHERE c.code = 'COND' AND u.code = 't';

INSERT INTO demo_norm.position_2nf
SELECT as_of_date, version_no, field_code, object_code, commodity_code, category_code, metric_code, quantity
FROM demo_norm.sheet_1nf;
INSERT INTO demo_norm.unit_3nf
SELECT DISTINCT unit_code, unit_name FROM demo_norm.commodity_2nf;
INSERT INTO demo_norm.commodity_3nf
SELECT commodity_code, commodity_name, unit_code FROM demo_norm.commodity_2nf;
INSERT INTO demo_norm.position_3nf SELECT * FROM demo_norm.position_2nf;

CREATE OR REPLACE VIEW demo_norm.sheet_from_3nf AS
SELECT p.as_of_date, p.version_no, p.field_code, f.field_name, p.object_code, o.object_name,
       p.commodity_code, c.commodity_name, c.unit_code, u.unit_name, p.category_code,
       p.metric_code, p.quantity, r.document_ref, r.approved_on, r.ptd_ref
FROM demo_norm.position_3nf AS p
JOIN demo_norm.release AS r USING (as_of_date, version_no)
JOIN demo_norm.counting_object AS o USING (field_code, object_code)
JOIN demo_norm.field AS f USING (field_code)
JOIN demo_norm.commodity_3nf AS c USING (commodity_code)
JOIN demo_norm.unit_3nf AS u ON u.unit_code = c.unit_code;

DO $$
BEGIN
  IF (SELECT count(*) FROM demo_norm.sheet_0nf) <> 2
     OR (SELECT count(*) FROM demo_norm.sheet_1nf) <> 6
     OR (SELECT count(*) FROM demo_norm.commodity_2nf) <> 2 THEN
    RAISE EXCEPTION 'Демонстрационный выпуск или справочник сырья загружен не полностью';
  END IF;
  IF EXISTS (
    (SELECT * FROM demo_norm.sheet_1nf EXCEPT ALL SELECT * FROM demo_norm.sheet_from_3nf)
    UNION ALL
    (SELECT * FROM demo_norm.sheet_from_3nf EXCEPT ALL SELECT * FROM demo_norm.sheet_1nf)
  ) THEN
    RAISE EXCEPTION 'Сборка из 3НФ изменила исходные позиции';
  END IF;
END;
$$;
COMMIT;

SELECT * FROM demo_norm.sheet_0nf ORDER BY object_code;
SELECT * FROM demo_norm.sheet_1nf ORDER BY object_code, metric_code;

-- 1НФ → 2НФ. Вставка выпуска до получения строк запасов.
BEGIN;
DO $$
BEGIN
  INSERT INTO demo_norm.sheet_1nf (as_of_date, version_no) VALUES (DATE '2025-12-31', 3);
  RAISE EXCEPTION 'Ожидался отказ вставки выпуска в плоскую таблицу';
EXCEPTION WHEN not_null_violation THEN
  RAISE NOTICE '1НФ: вставка отклонена, для выпуска без позиций отсутствуют поля позиции';
END;
$$;
INSERT INTO demo_norm.release (as_of_date, version_no) VALUES (DATE '2025-12-31', 3);
SELECT '2НФ: черновик зарегистрирован без позиции' AS result, version_no
FROM demo_norm.release WHERE version_no = 3;
ROLLBACK;

-- 1НФ → 2НФ. Исправление номера протокола в одном выпуске.
BEGIN;
UPDATE demo_norm.sheet_1nf SET document_ref = 'Протокол У-2026/02 (исправлен)'
WHERE as_of_date = DATE '2025-12-31' AND version_no = 2 AND object_code = 'N1';
SELECT '1НФ: протоколы разошлись' AS result, count(DISTINCT document_ref) AS protocols
FROM demo_norm.sheet_1nf WHERE as_of_date = DATE '2025-12-31' AND version_no = 2;

UPDATE demo_norm.release SET document_ref = 'Протокол У-2026/02 (исправлен)'
WHERE as_of_date = DATE '2025-12-31' AND version_no = 2;
SELECT '2НФ: у всех позиций один протокол' AS result, count(DISTINCT r.document_ref) AS protocols
FROM demo_norm.position_2nf AS p
JOIN demo_norm.release AS r USING (as_of_date, version_no)
WHERE p.as_of_date = DATE '2025-12-31' AND p.version_no = 2;
ROLLBACK;

-- 1НФ → 2НФ. Удаление всех позиций, включая последнюю.
BEGIN;
DELETE FROM demo_norm.sheet_1nf WHERE as_of_date = DATE '2025-12-31' AND version_no = 2;
SELECT '1НФ: протокол утрачен' AS result, count(DISTINCT document_ref) AS protocols
FROM demo_norm.sheet_1nf WHERE as_of_date = DATE '2025-12-31' AND version_no = 2;

DELETE FROM demo_norm.position_2nf WHERE as_of_date = DATE '2025-12-31' AND version_no = 2;
SELECT '2НФ: протокол сохранён' AS result, document_ref
FROM demo_norm.release WHERE as_of_date = DATE '2025-12-31' AND version_no = 2;
ROLLBACK;

-- 2НФ → 3НФ. Вставка новой единицы до назначения её виду сырья.
BEGIN;
DO $$
BEGIN
  INSERT INTO demo_norm.commodity_2nf (unit_code, unit_name) VALUES ('KG_DEMO', 'килограмм');
  RAISE EXCEPTION 'Ожидался отказ вставки единицы без сырья';
EXCEPTION WHEN not_null_violation THEN
  RAISE NOTICE '2НФ: вставка отклонена, единица хранится только в карточке сырья';
END;
$$;
INSERT INTO demo_norm.unit_3nf VALUES ('KG_DEMO', 'килограмм');
SELECT '3НФ: единица зарегистрирована без сырья' AS result, unit_code, unit_name
FROM demo_norm.unit_3nf WHERE unit_code = 'KG_DEMO';
ROLLBACK;

-- 2НФ → 3НФ. Исправление названия общей единицы.
BEGIN;
UPDATE demo_norm.commodity_2nf SET unit_name = 'тонна (уточнено)' WHERE commodity_code = 'OIL';
SELECT '2НФ: у одной единицы разные названия' AS result, count(DISTINCT unit_name) AS names
FROM demo_norm.commodity_2nf WHERE unit_code = 't';

UPDATE demo_norm.unit_3nf SET unit_name = 'тонна (уточнено)' WHERE unit_code = 't';
SELECT '3НФ: у обоих видов сырья одно название' AS result, count(DISTINCT u.unit_name) AS names
FROM demo_norm.commodity_3nf AS c
JOIN demo_norm.unit_3nf AS u USING (unit_code)
WHERE c.unit_code = 't';
ROLLBACK;

-- 2НФ → 3НФ. Удаляем позиции, затем карточки сырья с общей единицей.
BEGIN;
DELETE FROM demo_norm.position_2nf;
DELETE FROM demo_norm.commodity_2nf WHERE unit_code = 't';
SELECT '2НФ: единица утрачена' AS result, count(DISTINCT unit_code) AS units
FROM demo_norm.commodity_2nf WHERE unit_code = 't';

DELETE FROM demo_norm.position_3nf;
DELETE FROM demo_norm.commodity_3nf WHERE unit_code = 't';
SELECT '3НФ: единица сохранена' AS result, unit_code, unit_name
FROM demo_norm.unit_3nf WHERE unit_code = 't';
ROLLBACK;
