-- Общая подготовка для Q1 и Q2. WHERE оставляет утверждённые версии
-- на нужную дату, ORDER BY и LIMIT выбирают выпуск с наибольшим номером.
-- Представление временное. Для запуска Q1 или Q2 отдельно сначала
-- выполните этот блок в том же SQL-сеансе.
CREATE OR REPLACE TEMP VIEW business_current_version AS
SELECT id, as_of_date, version_no
FROM coursework.assessment_version
WHERE as_of_date = DATE '2025-12-31'
  AND status = 'APPROVED'
ORDER BY version_no DESC
LIMIT 1;

-- Q1. Сколько остаточных извлекаемых запасов по месторождениям и видам сырья?
-- Соединяем единственный выпуск с позициями, затем берём названия
-- месторождения, сырьё и его единицу из справочников. WHERE оставляет
-- остаточный показатель. GROUP BY собирает итог SUM для каждой пары
-- месторождения и сырья в выбранном выпуске.
SELECT v.as_of_date, v.version_no, f.code AS field_code, f.name AS field_name,
       c.code AS commodity, u.code AS unit, sum(s.quantity) AS quantity
FROM pg_temp.business_current_version AS v
JOIN coursework.reserve_snapshot AS s ON s.version_id = v.id
JOIN coursework.field AS f ON f.id = s.field_id
JOIN coursework.commodity AS c ON c.id = s.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_metric AS m ON m.id = s.metric_id
WHERE m.code = 'REC_REMAINING'
GROUP BY v.as_of_date, v.version_no, f.id, c.code, u.code
ORDER BY f.code, c.code;

-- Q2. Как распределены остатки нефти в Ромашкинском месторождении?
-- По паре (field_id, object_no) берём объект. Справочники дают категорию,
-- сырьё и единицу. WHERE ограничивает месторождение, сырьё и показатель.
-- Строки уже имеют нужную детализацию, поэтому суммирование не требуется.
SELECT v.as_of_date, v.version_no, o.code AS object_code, o.name AS object_name,
       rc.code AS category, c.code AS commodity, u.code AS unit, s.quantity
FROM pg_temp.business_current_version AS v
JOIN coursework.reserve_snapshot AS s ON s.version_id = v.id
JOIN coursework.counting_object AS o USING (field_id, object_no)
JOIN coursework.field AS f ON f.id = s.field_id
JOIN coursework.commodity AS c ON c.id = s.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_category AS rc ON rc.id = s.category_id
JOIN coursework.reserve_metric AS m ON m.id = s.metric_id
WHERE f.code = 'NORTH'
  AND c.code = 'OIL'
  AND m.code = 'REC_REMAINING'
ORDER BY o.code, rc.code;

-- Q3. Как изменились остатки нефти по сравнению с предыдущей отчётной датой?
-- latest_versions оставляет последнюю утверждённую версию на каждую дату.
-- Коррелированный подзапрос ищет MAX только для даты внешней строки v.
-- daily_totals берёт коды месторождения, сырья, единицы и показателя из
-- справочников. LEFT JOIN сохраняет дату, даже если на неё нет позиций.
-- GROUP BY считает итог по дате. LAG берёт предыдущий итог по порядку дат.
WITH latest_versions AS (
  SELECT v.id, v.as_of_date, v.version_no
  FROM coursework.assessment_version AS v
  WHERE v.status = 'APPROVED'
    AND v.as_of_date BETWEEN DATE '2024-01-01' AND DATE '2025-12-31'
    AND v.version_no = (
      SELECT max(candidate.version_no)
      FROM coursework.assessment_version AS candidate
      WHERE candidate.as_of_date = v.as_of_date
        AND candidate.status = 'APPROVED'
    )
), daily_totals AS (
  SELECT v.as_of_date, v.version_no, f.code AS field_code,
         c.code AS commodity, u.code AS unit, sum(s.quantity) AS quantity
  FROM latest_versions AS v
  JOIN coursework.field AS f ON f.code = 'NORTH'
  JOIN coursework.commodity AS c ON c.code = 'OIL'
  JOIN coursework.unit AS u ON u.id = c.unit_id
  JOIN coursework.reserve_metric AS m ON m.code = 'REC_REMAINING'
  LEFT JOIN coursework.reserve_snapshot AS s
    ON s.version_id = v.id
   AND s.field_id = f.id
   AND s.commodity_id = c.id
   AND s.metric_id = m.id
  GROUP BY v.as_of_date, v.version_no, f.code, c.code, u.code
)
SELECT as_of_date, version_no, field_code, commodity, unit, quantity,
       quantity - lag(quantity) OVER (ORDER BY as_of_date) AS change_quantity
FROM daily_totals
ORDER BY as_of_date;

-- Q4. Какие позиции добавились, исчезли или изменились между версиями 1 и 2?
-- К строкам запасов присоединяем выпуск и отбираем две утверждённые версии
-- на одну дату. Сравнение возможно, только если найдены обе версии.
-- GROUP BY собирает строку по полному ключу без номера версии.
-- MAX с FILTER переносит единственный объём из каждой версии в свою колонку.
-- NULL означает отсутствие позиции, IS DISTINCT FROM оставляет различия.
-- Справочники превращают идентификаторы позиции в коды и единицу.
WITH selected_versions AS (
  SELECT id, version_no
  FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31'
    AND status = 'APPROVED'
    AND version_no IN (1, 2)
), quantities_by_position AS (
  SELECT s.field_id, s.object_no, s.commodity_id, s.category_id, s.metric_id,
         max(s.quantity) FILTER (WHERE v.version_no = 1) AS previous_quantity,
         max(s.quantity) FILTER (WHERE v.version_no = 2) AS current_quantity
  FROM coursework.reserve_snapshot AS s
  JOIN selected_versions AS v ON v.id = s.version_id
  WHERE (SELECT count(*) FROM selected_versions) = 2
  GROUP BY s.field_id, s.object_no, s.commodity_id, s.category_id, s.metric_id
)
SELECT f.code AS field_code, o.code AS object_code, c.code AS commodity,
       rc.code AS category, m.code AS metric, u.code AS unit,
       p.previous_quantity, p.current_quantity,
       p.current_quantity - p.previous_quantity AS change_quantity,
       CASE
         WHEN p.previous_quantity IS NULL THEN 'добавлено'
         WHEN p.current_quantity IS NULL THEN 'исключено'
         ELSE 'изменено'
       END AS change_type
FROM quantities_by_position AS p
JOIN coursework.counting_object AS o USING (field_id, object_no)
JOIN coursework.field AS f ON f.id = o.field_id
JOIN coursework.commodity AS c ON c.id = p.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_category AS rc ON rc.id = p.category_id
JOIN coursework.reserve_metric AS m ON m.id = p.metric_id
WHERE p.previous_quantity IS DISTINCT FROM p.current_quantity
ORDER BY f.code, o.code, c.code, rc.code, m.code;

-- Q5. Какой протокол у последнего выпуска и изменилась ли редакция ПТД?
-- Нужна только таблица выпусков. WHERE оставляет утверждённые версии
-- выбранной даты, а LAG по номеру версии берёт предыдущий номер и ПТД.
-- После вычисления окна выбираем последнюю строку. CASE даёт NULL,
-- когда предыдущей версии нет. IS DISTINCT FROM учитывает пустую ссылку.
WITH version_history AS (
  SELECT as_of_date, version_no, document_ref, approved_on, ptd_ref,
         lag(version_no) OVER version_order AS previous_version_no,
         lag(ptd_ref) OVER version_order AS previous_ptd_ref
  FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31'
    AND status = 'APPROVED'
  WINDOW version_order AS (ORDER BY version_no)
)
SELECT as_of_date, version_no, document_ref, approved_on, ptd_ref,
       previous_version_no, previous_ptd_ref,
       CASE
         WHEN previous_version_no IS NOT NULL THEN ptd_ref IS DISTINCT FROM previous_ptd_ref
       END AS ptd_changed
FROM version_history
ORDER BY version_no DESC
LIMIT 1;

DROP VIEW pg_temp.business_current_version;
