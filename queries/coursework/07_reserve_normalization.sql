-- Практикум по нормализации ведомости запасов.
-- Запуск целиком в базе с установленной coursework и её учебными данными.
-- Повторный запуск сохраняет исходные строки. Таблицы coursework читаются при сверке.
BEGIN;

CREATE SCHEMA IF NOT EXISTS source;
CREATE SCHEMA IF NOT EXISTS nf_lesson;
COMMENT ON SCHEMA source IS 'Исходные ведомости и ожидаемый состав новых выпусков запасов.';
COMMENT ON SCHEMA nf_lesson IS 'Шаги нормализации учебной ведомости и сверка с coursework.';

-- Исходная ведомость. Общие сведения повторяются, в одной строке несколько показателей.
CREATE TABLE IF NOT EXISTS source.reserve_report_raw (
  file_name text NOT NULL,
  row_no integer NOT NULL CHECK (row_no > 0),
  report_date text NOT NULL,
  version_no text NOT NULL,
  document_ref text NOT NULL,
  field_code text NOT NULL,
  field_name text NOT NULL,
  object_code text NOT NULL,
  object_name text NOT NULL,
  commodity_code text NOT NULL,
  commodity_name text NOT NULL,
  category_code text NOT NULL,
  input_unit text NOT NULL,
  metric_values jsonb NOT NULL CHECK (jsonb_typeof(metric_values) = 'array'),
  PRIMARY KEY (file_name, row_no)
);

COMMENT ON TABLE source.reserve_report_raw IS 'Синтетическая исходная ведомость с текстовыми числами и списком показателей.';

INSERT INTO source.reserve_report_raw (
  file_name, row_no, report_date, version_no, document_ref, field_code, field_name,
  object_code, object_name, commodity_code, commodity_name, category_code, input_unit, metric_values
) VALUES
  ('учебная_ведомость_2025_v2', 1, '31.12.2025', '2', 'Протокол У-2026/02',
   'NORTH', 'Ромашкинское', 'N1', 'Учебный объект N1', 'OIL', 'Нефть', 'A', 'тыс. т',
   '[{"code":"GEO_INITIAL","quantity":"19,0"},{"code":"REC_INITIAL","quantity":"11,7"},{"code":"REC_REMAINING","quantity":"8,4"}]'),
  ('учебная_ведомость_2025_v2', 2, '31.12.2025', '2', 'Протокол У-2026/02',
   'NORTH', 'Ромашкинское', 'N2', 'Учебный объект N2', 'OIL', 'Нефть', 'B1', 'тыс. т',
   '[{"code":"GEO_INITIAL","quantity":"6,1"},{"code":"REC_INITIAL","quantity":"3,5"},{"code":"REC_REMAINING","quantity":"2,9"}]'),
  ('учебная_ведомость_2025_v2', 3, '31.12.2025', '2', 'Протокол У-2026/02',
   'EAST', 'Уренгойское', 'E1', 'Учебный объект E1', 'GAS', 'Газ', 'A', 'тыс. м³',
   '[{"code":"GEO_INITIAL","quantity":"55000"},{"code":"REC_INITIAL","quantity":"39800"},{"code":"REC_REMAINING","quantity":"32000"}]'),
  ('учебная_ведомость_2025_v2', 4, '31.12.2025', '2', 'Протокол У-2026/02',
   'EAST', 'Уренгойское', 'E1', 'Учебный объект E1', 'COND', 'Газовый конденсат', 'A', 'т',
   '[{"code":"GEO_INITIAL","quantity":"1800"},{"code":"REC_INITIAL","quantity":"800"},{"code":"REC_REMAINING","quantity":"0"}]')
ON CONFLICT (file_name, row_no) DO NOTHING;

-- 1НФ. Одна строка на показатель. Параллельно приводим дату и число к их типам,
-- переводим тысячи тонн в тонны. Протокол и названия по-прежнему повторяются.
CREATE OR REPLACE VIEW nf_lesson.reserve_report_1nf AS
SELECT raw.file_name, raw.row_no, to_date(raw.report_date, 'DD.MM.YYYY') AS as_of_date,
       raw.version_no::integer AS version_no, raw.document_ref,
       raw.field_code, raw.field_name, raw.object_code, raw.object_name,
       raw.commodity_code, raw.commodity_name, raw.category_code, metric.code AS metric_code,
       conversion.unit_code, conversion.unit_name,
       (replace(metric.quantity, ',', '.')::numeric * conversion.multiplier)::numeric(22,6) AS quantity
FROM source.reserve_report_raw raw
CROSS JOIN LATERAL jsonb_to_recordset(raw.metric_values) AS metric(code text, quantity text)
JOIN (VALUES ('тыс. т', 't', 'Тонна', 1000),
             ('т', 't', 'Тонна', 1),
             ('тыс. м³', 'thousand_m3', 'Тысяча кубических метров', 1))
  AS conversion(input_unit, unit_code, unit_name, multiplier)
  ON conversion.input_unit = raw.input_unit;

-- Аномалии 1НФ. Для пустого выпуска пришлось бы создать позицию без полного ключа.
-- При изменении протокола нужно исправить все позиции выпуска.
-- При удалении всех позиций теряются сведения о выпуске.
-- Бизнес-ключ позиции: дата, версия, месторождение, объект, сырьё, категория, показатель.
-- 2НФ. Сведения о выпуске, геологических объектах и сырье зависят лишь от частей ключа.
CREATE OR REPLACE VIEW nf_lesson.assessment_version_2nf AS
SELECT DISTINCT as_of_date, version_no, document_ref
FROM nf_lesson.reserve_report_1nf;

CREATE OR REPLACE VIEW nf_lesson.field_2nf AS
SELECT DISTINCT field_code, field_name FROM nf_lesson.reserve_report_1nf;

CREATE OR REPLACE VIEW nf_lesson.counting_object_2nf AS
SELECT DISTINCT field_code, object_code, object_name FROM nf_lesson.reserve_report_1nf;

CREATE OR REPLACE VIEW nf_lesson.commodity_2nf AS
SELECT DISTINCT commodity_code, commodity_name, unit_code, unit_name
FROM nf_lesson.reserve_report_1nf;

CREATE OR REPLACE VIEW nf_lesson.reserve_position_2nf AS
SELECT as_of_date, version_no, field_code, object_code, commodity_code, category_code,
       metric_code, quantity
FROM nf_lesson.reserve_report_1nf;

-- 3НФ. Вид сырья задаёт код единицы, а её код задаёт название.
-- Остальные отношения 2НФ в этой ведомости сохраняют свою структуру.
CREATE OR REPLACE VIEW nf_lesson.unit_3nf AS
SELECT DISTINCT unit_code, unit_name FROM nf_lesson.commodity_2nf;

CREATE OR REPLACE VIEW nf_lesson.commodity_3nf AS
SELECT DISTINCT commodity_code, commodity_name, unit_code FROM nf_lesson.commodity_2nf;

-- Воссоздаём отчёт из нормализованных отношений для проверки декомпозиции.
CREATE OR REPLACE VIEW nf_lesson.reserve_report_rebuilt AS
SELECT p.as_of_date, p.version_no, v.document_ref,
       p.field_code, f.field_name, p.object_code, o.object_name,
       p.commodity_code, c.commodity_name, p.category_code, p.metric_code,
       c.unit_code, u.unit_name, p.quantity
FROM nf_lesson.reserve_position_2nf p
JOIN nf_lesson.assessment_version_2nf v USING (as_of_date, version_no)
JOIN nf_lesson.field_2nf f USING (field_code)
JOIN nf_lesson.counting_object_2nf o USING (field_code, object_code)
JOIN nf_lesson.commodity_3nf c USING (commodity_code)
JOIN nf_lesson.unit_3nf u USING (unit_code);

COMMIT;

-- В DBeaver поставьте курсор на нужный SELECT и выполните его отдельно.
SELECT * FROM source.reserve_report_raw ORDER BY file_name, row_no;

-- Смотрим столбцы и типы исходной таблицы и представления 1НФ.
SELECT table_schema, table_name, ordinal_position, column_name, data_type
FROM information_schema.columns
WHERE (table_schema, table_name) IN (
  ('source', 'reserve_report_raw'),
  ('nf_lesson', 'reserve_report_1nf')
)
ORDER BY table_schema, table_name, ordinal_position;

-- В ведомости показатели лежат в массиве JSONB. Разворачиваем массив построчно,
-- затем оператор ->> извлекает значения полей каждого объекта как текст.
SELECT raw.row_no, raw.object_code, raw.input_unit,
       item.metric_json,
       item.metric_json ->> 'code' AS metric_code,
       item.metric_json ->> 'quantity' AS quantity_text
FROM source.reserve_report_raw raw
CROSS JOIN LATERAL jsonb_array_elements(raw.metric_values) AS item(metric_json)
ORDER BY raw.file_name, raw.row_no, metric_code;

-- Сравните с 1НФ, где количество уже имеет числовой тип и каноническую единицу.
SELECT * FROM nf_lesson.reserve_report_1nf ORDER BY row_no, metric_code;
SELECT * FROM nf_lesson.assessment_version_2nf ORDER BY as_of_date, version_no;
SELECT * FROM nf_lesson.commodity_2nf ORDER BY commodity_code;
SELECT * FROM nf_lesson.commodity_3nf ORDER BY commodity_code;
SELECT * FROM nf_lesson.unit_3nf ORDER BY unit_code;

-- Сверка примера с рабочей БД. Для исходного набора все 12 строк должны совпасть.
SELECT demo.field_code, demo.object_code, demo.commodity_code, demo.category_code,
       demo.metric_code, demo.quantity AS normalized_quantity, s.quantity AS coursework_quantity,
       s.quantity IS NOT DISTINCT FROM demo.quantity AND u.code IS NOT DISTINCT FROM demo.unit_code
         AND v.document_ref IS NOT DISTINCT FROM demo.document_ref AS matches
FROM nf_lesson.reserve_report_rebuilt demo
LEFT JOIN coursework.assessment_version v USING (as_of_date, version_no)
LEFT JOIN coursework.field f ON f.code = demo.field_code
LEFT JOIN coursework.counting_object o ON o.field_id = f.id AND o.code = demo.object_code
LEFT JOIN coursework.commodity c ON c.code = demo.commodity_code
LEFT JOIN coursework.unit u ON u.id = c.unit_id
LEFT JOIN coursework.reserve_category cat ON cat.code = demo.category_code
LEFT JOIN coursework.reserve_metric m ON m.code = demo.metric_code
LEFT JOIN coursework.reserve_snapshot s
  ON (s.version_id, s.field_id, s.object_no, s.commodity_id, s.category_id, s.metric_id)
   = (v.id, o.field_id, o.object_no, c.id, cat.id, m.id)
ORDER BY demo.field_code, demo.object_code, demo.commodity_code, demo.metric_code;
