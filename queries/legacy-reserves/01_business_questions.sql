-- Важное ограничение: на дату выбираем одну последнюю утверждённую оценку на залежь.
-- Q1. Остаточные извлекаемые запасы нефти по месторождениям на 2025-12-31.
WITH latest AS (
  SELECT DISTINCT ON (a.reservoir_id) a.reserve_assessment_id,a.reservoir_id
  FROM reserves.reserve_assessment a
  WHERE a.status='approved' AND a.as_of_date <= DATE '2025-12-31'
  ORDER BY a.reservoir_id,a.as_of_date DESC,a.revision_no DESC
)
SELECT f.name AS field_name, SUM(v.recoverable_remaining) AS remaining_oil_t
FROM latest l
JOIN reserves.reservoir r ON r.reservoir_id=l.reservoir_id
JOIN reserves.field f ON f.field_id=r.field_id
JOIN reserves.reserve_volume v ON v.reserve_assessment_id=l.reserve_assessment_id
JOIN reserves.hydrocarbon_type h ON h.hydrocarbon_type_id=v.hydrocarbon_type_id
WHERE h.code='OIL'
GROUP BY f.field_id,f.name ORDER BY remaining_oil_t DESC;

-- Q2. Топ-5 по извлекаемым запасам категории C1. Коррелированный подзапрос.
SELECT f.name, SUM(v.recoverable_remaining) AS remaining_c1_oil_t
FROM reserves.field f
JOIN reserves.reservoir r ON r.field_id=f.field_id
JOIN reserves.reserve_assessment a ON a.reserve_assessment_id = (
 SELECT a2.reserve_assessment_id
 FROM reserves.reserve_assessment a2
 WHERE a2.reservoir_id=r.reservoir_id AND a2.status='approved' AND a2.as_of_date <= DATE '2025-12-31'
 ORDER BY a2.as_of_date DESC,a2.revision_no DESC LIMIT 1
)
JOIN reserves.reserve_volume v ON v.reserve_assessment_id=a.reserve_assessment_id
JOIN reserves.hydrocarbon_type h ON h.hydrocarbon_type_id=v.hydrocarbon_type_id AND h.code='OIL'
JOIN reserves.reserve_category c ON c.reserve_category_id=v.reserve_category_id AND c.code='C1'
GROUP BY f.field_id,f.name ORDER BY remaining_c1_oil_t DESC LIMIT 5;

-- Q3. Динамика остатков и прирост год к году (оконная функция).
WITH annual AS (
 SELECT f.field_id,f.name,a.as_of_date,SUM(v.recoverable_remaining) AS remaining_t
 FROM reserves.field f
 JOIN reserves.reservoir r ON r.field_id=f.field_id
 JOIN reserves.reserve_assessment a ON a.reservoir_id=r.reservoir_id AND a.status='approved'
 JOIN reserves.reserve_volume v ON v.reserve_assessment_id=a.reserve_assessment_id
 JOIN reserves.hydrocarbon_type h ON h.hydrocarbon_type_id=v.hydrocarbon_type_id AND h.code='OIL'
 WHERE f.field_id=1
 GROUP BY f.field_id,f.name,a.as_of_date
)
SELECT name,as_of_date,remaining_t,remaining_t - LAG(remaining_t) OVER (ORDER BY as_of_date) AS change_t
FROM annual ORDER BY as_of_date;

-- Q4. Доля добычи относительно первоначальных извлекаемых запасов (по последней оценке; учебный показатель).
WITH latest AS (
 SELECT DISTINCT ON (a.reservoir_id) a.reserve_assessment_id,a.reservoir_id
 FROM reserves.reserve_assessment a WHERE a.status='approved' AND a.as_of_date<=DATE '2025-12-31'
 ORDER BY a.reservoir_id,a.as_of_date DESC,a.revision_no DESC
), initial AS (
 SELECT r.field_id,SUM(v.recoverable_initial) AS initial_t
 FROM latest l JOIN reserves.reservoir r ON r.reservoir_id=l.reservoir_id
 JOIN reserves.reserve_volume v ON v.reserve_assessment_id=l.reserve_assessment_id
 JOIN reserves.hydrocarbon_type h ON h.hydrocarbon_type_id=v.hydrocarbon_type_id AND h.code='OIL'
 GROUP BY r.field_id
), prod AS (
 SELECT r.field_id,SUM(p.produced_quantity) AS produced_t
 FROM reserves.production_record p
 JOIN reserves.reservoir r ON r.reservoir_id=p.reservoir_id
 JOIN reserves.hydrocarbon_type h ON h.hydrocarbon_type_id=p.hydrocarbon_type_id AND h.code='OIL'
 WHERE p.production_month < DATE '2026-01-01'
 GROUP BY r.field_id
)
SELECT f.name,prod.produced_t,initial.initial_t,
 ROUND(100*prod.produced_t/NULLIF(initial.initial_t,0),2) AS depletion_pct
FROM initial JOIN prod ON prod.field_id=initial.field_id
JOIN reserves.field f ON f.field_id=initial.field_id ORDER BY depletion_pct DESC NULLS LAST;

-- Q5. Положительное изменение оценки геологических запасов нефти за 2024–2025.
WITH totals AS (
 SELECT f.field_id,f.name,a.as_of_date,SUM(v.geological_initial) AS geological_t
 FROM reserves.field f JOIN reserves.reservoir r ON r.field_id=f.field_id
 JOIN reserves.reserve_assessment a ON a.reservoir_id=r.reservoir_id AND a.status='approved'
 JOIN reserves.reserve_volume v ON v.reserve_assessment_id=a.reserve_assessment_id
 JOIN reserves.hydrocarbon_type h ON h.hydrocarbon_type_id=v.hydrocarbon_type_id AND h.code='OIL'
 WHERE a.as_of_date IN (DATE '2024-12-31',DATE '2025-12-31')
 GROUP BY f.field_id,f.name,a.as_of_date
)
SELECT t25.name, t25.geological_t-t24.geological_t AS increase_t
FROM totals t25 JOIN totals t24 ON t25.field_id=t24.field_id
WHERE t25.as_of_date=DATE '2025-12-31' AND t24.as_of_date=DATE '2024-12-31'
AND t25.geological_t>t24.geological_t ORDER BY increase_t DESC;
