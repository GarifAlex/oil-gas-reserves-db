BEGIN;

INSERT INTO coursework.field (code, name)
VALUES ('NORTH', 'Ромашкинское'), ('EAST', 'Уренгойское');

INSERT INTO coursework.reservoir (code, name)
VALUES ('NORTH-R1', 'Учебная нефтяная залежь Ромашкинского месторождения'), ('EAST-R1', 'Учебная газоконденсатная залежь Уренгойского месторождения');

INSERT INTO coursework.layer (code, name)
VALUES ('L1', 'Д1 — пашийский горизонт'),
       ('L2', 'Д0 — кыновский горизонт'),
       ('L3', 'Д2 — муллинский горизонт'),
       ('L4', 'Ач3 — ачимовский пласт');

INSERT INTO coursework.geo_unit (field_id, geo_unit_no, reservoir_id, layer_id)
SELECT f.id, g.geo_unit_no, r.id, l.id
FROM (VALUES ('NORTH', 1, 'L1'), ('NORTH', 2, 'L2'), ('NORTH', 3, 'L3'), ('EAST', 1, 'L4'))
  AS g(field_code, geo_unit_no, layer_code)
JOIN coursework.field f ON f.code = g.field_code
JOIN coursework.reservoir r ON r.code = g.field_code || '-R1'
JOIN coursework.layer l ON l.code = g.layer_code;

INSERT INTO coursework.counting_object (field_id, object_no, code, name)
SELECT f.id, o.object_no, o.code, o.name
FROM (VALUES ('NORTH', 1, 'N1', 'Учебный объект N1'),
             ('NORTH', 2, 'N2', 'Учебный объект N2'),
             ('EAST', 1, 'E1', 'Учебный объект E1'))
  AS o(field_code, object_no, code, name)
JOIN coursework.field f ON f.code = o.field_code;

INSERT INTO coursework.counting_object_geo (field_id, object_no, geo_unit_no, valid_from, valid_to)
SELECT f.id, g.object_no, g.geo_unit_no, g.valid_from, g.valid_to
FROM (VALUES ('NORTH', 1, 1, DATE '2020-01-01', DATE '2025-01-01'),
             ('NORTH', 1, 1, DATE '2025-01-01', NULL),
             ('NORTH', 1, 2, DATE '2025-01-01', NULL),
             ('NORTH', 2, 3, DATE '2020-01-01', NULL),
             ('EAST', 1, 1, DATE '2020-01-01', NULL))
  AS g(field_code, object_no, geo_unit_no, valid_from, valid_to)
JOIN coursework.field f ON f.code = g.field_code;

INSERT INTO coursework.unit (code, name)
VALUES ('t', 'Тонна'), ('thousand_m3', 'Тысяча кубических метров');

INSERT INTO coursework.commodity (code, name, unit_id)
SELECT c.code, c.name, u.id
FROM (VALUES ('OIL', 'Нефть', 't'), ('GAS', 'Газ', 'thousand_m3'),
             ('COND', 'Газовый конденсат', 't')) AS c(code, name, unit_code)
JOIN coursework.unit u ON u.code = c.unit_code;

INSERT INTO coursework.reserve_category (code, name)
VALUES ('A', 'Категория A'), ('B1', 'Категория B1'), ('B2', 'Категория B2'),
       ('C1', 'Категория C1'), ('C2', 'Категория C2');

INSERT INTO coursework.reserve_metric (code, name)
VALUES ('GEO_INITIAL', 'Первоначальные геологические запасы'),
       ('REC_INITIAL', 'Первоначальные извлекаемые запасы'),
       ('REC_REMAINING', 'Остаточные извлекаемые запасы');

INSERT INTO coursework.assessment_version (as_of_date, version_no, document_ref, approved_on, ptd_ref)
VALUES (DATE '2024-12-31', 1, 'Протокол У-2025/01', DATE '2025-02-10', NULL),
       (DATE '2025-12-31', 1, 'Протокол У-2026/01', DATE '2026-02-10', 'ПТД-У/01, ред. 1'),
       (DATE '2025-12-31', 2, 'Протокол У-2026/02', DATE '2026-03-10', 'ПТД-У/01, ред. 2'),
       (DATE '2025-12-31', 3, NULL, NULL, NULL);

INSERT INTO coursework.reserve_snapshot
  (version_id, field_id, object_no, commodity_id, category_id, metric_id, quantity)
SELECT v.id, o.field_id, o.object_no, c.id, rc.id, m.id, measure.quantity
FROM (VALUES
  (DATE '2024-12-31', 1, 'NORTH', 'N1', 'OIL', 'A', 18000, 11000, 8200),
  (DATE '2024-12-31', 1, 'NORTH', 'N2', 'OIL', 'C1', 6000, 3400, 3000),
  (DATE '2024-12-31', 1, 'EAST',  'E1', 'GAS', 'A', 56000, 40000, 35000),
  (DATE '2024-12-31', 1, 'EAST',  'E1', 'COND', 'A', 1800, 800, 600),
  (DATE '2025-12-31', 1, 'NORTH', 'N1', 'OIL', 'A', 18000, 11000, 7700),
  (DATE '2025-12-31', 1, 'NORTH', 'N2', 'OIL', 'C1', 6000, 3400, 2800),
  (DATE '2025-12-31', 1, 'EAST',  'E1', 'GAS', 'A', 55000, 39800, 32000),
  (DATE '2025-12-31', 1, 'EAST',  'E1', 'COND', 'A', 1800, 800, 0),
  (DATE '2025-12-31', 2, 'NORTH', 'N1', 'OIL', 'A', 19000, 11700, 8400),
  (DATE '2025-12-31', 2, 'NORTH', 'N2', 'OIL', 'B1', 6100, 3500, 2900),
  (DATE '2025-12-31', 2, 'EAST',  'E1', 'GAS', 'A', 55000, 39800, 32000),
  (DATE '2025-12-31', 2, 'EAST',  'E1', 'COND', 'A', 1800, 800, 0)
) AS s(as_of_date, version_no, field_code, object_code, commodity_code, category_code,
       geological, recoverable, remaining)
JOIN coursework.assessment_version v USING (as_of_date, version_no)
JOIN coursework.field f ON f.code = s.field_code
JOIN coursework.counting_object o ON o.field_id = f.id AND o.code = s.object_code
JOIN coursework.commodity c ON c.code = s.commodity_code
JOIN coursework.reserve_category rc ON rc.code = s.category_code
CROSS JOIN LATERAL (VALUES ('GEO_INITIAL', s.geological), ('REC_INITIAL', s.recoverable),
                          ('REC_REMAINING', s.remaining)) AS measure(code, quantity)
JOIN coursework.reserve_metric m ON m.code = measure.code;

UPDATE coursework.assessment_version
SET status = 'APPROVED'
WHERE approved_on IS NOT NULL;

COMMIT;
