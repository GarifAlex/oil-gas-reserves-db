-- Q1. Остаточные извлекаемые запасы по месторождению и виду сырья.
WITH current_version AS (
  SELECT id, as_of_date, version_no
  FROM coursework.assessment_version
  WHERE status = 'APPROVED' AND as_of_date = DATE '2025-12-31'
  ORDER BY version_no DESC LIMIT 1
)
SELECT v.as_of_date, v.version_no, f.code AS field_code, f.name AS field_name,
       c.code AS commodity, u.code AS unit, sum(s.quantity) AS quantity
FROM current_version v
JOIN coursework.reserve_snapshot s ON s.version_id = v.id
JOIN coursework.field f ON f.id = s.field_id
JOIN coursework.commodity c ON c.id = s.commodity_id
JOIN coursework.unit u ON u.id = c.unit_id
JOIN coursework.reserve_metric m ON m.id = s.metric_id AND m.code = 'REC_REMAINING'
GROUP BY v.as_of_date, v.version_no, f.id, c.code, u.code
ORDER BY f.code, c.code;

-- Q2. Детализация по подсчётным объектам и категориям.
WITH current_version AS (
  SELECT id, as_of_date, version_no
  FROM coursework.assessment_version
  WHERE status = 'APPROVED' AND as_of_date = DATE '2025-12-31'
  ORDER BY version_no DESC LIMIT 1
)
SELECT v.as_of_date, v.version_no, o.code AS object_code, o.name AS object_name,
       rc.code AS category, c.code AS commodity, u.code AS unit, s.quantity
FROM current_version v
JOIN coursework.reserve_snapshot s ON s.version_id = v.id
JOIN coursework.field f ON f.id = s.field_id AND f.code = 'NORTH'
JOIN coursework.counting_object o ON (o.field_id, o.object_no) = (s.field_id, s.object_no)
JOIN coursework.commodity c ON c.id = s.commodity_id AND c.code = 'OIL'
JOIN coursework.unit u ON u.id = c.unit_id
JOIN coursework.reserve_category rc ON rc.id = s.category_id
JOIN coursework.reserve_metric m ON m.id = s.metric_id AND m.code = 'REC_REMAINING'
ORDER BY o.code, rc.code;

-- Q3. Динамика по месторождению, виду сырья и отчётной дате.
WITH latest AS (
  SELECT v.id, v.as_of_date, v.version_no
  FROM coursework.assessment_version v
  WHERE v.status = 'APPROVED'
    AND v.as_of_date BETWEEN DATE '2024-01-01' AND DATE '2025-12-31'
    AND v.version_no = (
      SELECT max(other.version_no)
      FROM coursework.assessment_version other
      WHERE other.as_of_date = v.as_of_date AND other.status = 'APPROVED'
    )
), totals AS (
  SELECT v.as_of_date, v.version_no, f.code AS field_code, c.code AS commodity,
         u.code AS unit, sum(s.quantity) AS quantity
  FROM latest v
  JOIN coursework.field f ON f.code = 'NORTH'
  JOIN coursework.commodity c ON c.code = 'OIL'
  JOIN coursework.unit u ON u.id = c.unit_id
  JOIN coursework.reserve_metric m ON m.code = 'REC_REMAINING'
  LEFT JOIN coursework.reserve_snapshot s
    ON s.version_id = v.id AND s.field_id = f.id AND s.commodity_id = c.id AND s.metric_id = m.id
  GROUP BY v.as_of_date, v.version_no, f.code, c.code, u.code
)
SELECT *, quantity - lag(quantity) OVER (ORDER BY as_of_date) AS change_quantity
FROM totals ORDER BY as_of_date;

-- Q4. Сопоставление двух утверждённых версий на одну дату.
WITH selected AS (
  SELECT old.id AS old_id, new.id AS new_id
  FROM coursework.assessment_version old
  JOIN coursework.assessment_version new ON new.as_of_date = old.as_of_date
  WHERE old.as_of_date = DATE '2025-12-31' AND old.version_no = 1 AND new.version_no = 2
    AND old.status = 'APPROVED' AND new.status = 'APPROVED'
), before_revision AS (
  SELECT s.* FROM selected v JOIN coursework.reserve_snapshot s ON s.version_id = v.old_id
), after_revision AS (
  SELECT s.* FROM selected v JOIN coursework.reserve_snapshot s ON s.version_id = v.new_id
), comparison AS (
  SELECT field_id, object_no, commodity_id, category_id, metric_id,
         b.quantity AS previous_quantity, a.quantity AS current_quantity,
         a.quantity - b.quantity AS change_quantity,
         CASE
           WHEN b.version_id IS NULL THEN 'добавлено'
           WHEN a.version_id IS NULL THEN 'исключено'
           ELSE 'изменено'
         END AS change_type
  FROM before_revision b
  FULL JOIN after_revision a USING (field_id, object_no, commodity_id, category_id, metric_id)
  WHERE b.quantity IS DISTINCT FROM a.quantity
)
SELECT f.code AS field_code, o.code AS object_code, c.code AS commodity, rc.code AS category,
       m.code AS metric, u.code AS unit, s.previous_quantity, s.current_quantity,
       s.change_quantity, s.change_type
FROM comparison s
JOIN coursework.field f ON f.id = s.field_id
JOIN coursework.counting_object o ON (o.field_id, o.object_no) = (s.field_id, s.object_no)
JOIN coursework.commodity c ON c.id = s.commodity_id
JOIN coursework.unit u ON u.id = c.unit_id
JOIN coursework.reserve_category rc ON rc.id = s.category_id
JOIN coursework.reserve_metric m ON m.id = s.metric_id
ORDER BY f.code, o.code, c.code, rc.code, m.code;

-- Q5. Документы для последней утверждённой версии и изменение редакции ПТД.
WITH versions AS (
  SELECT as_of_date, version_no, document_ref, approved_on, ptd_ref,
         lag(version_no) OVER (ORDER BY version_no) AS previous_version_no,
         lag(ptd_ref) OVER (ORDER BY version_no) AS previous_ptd_ref
  FROM coursework.assessment_version
  WHERE status = 'APPROVED' AND as_of_date = DATE '2025-12-31'
)
SELECT *, CASE WHEN previous_version_no IS NOT NULL
               THEN ptd_ref IS DISTINCT FROM previous_ptd_ref END AS ptd_changed
FROM versions ORDER BY version_no DESC LIMIT 1;
