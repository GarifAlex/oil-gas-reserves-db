-- СИНТЕТИЧЕСКИЕ ДАННЫЕ. Использовать на чистой схеме reserves после ddl/legacy-reserves/01_schema.sql.
INSERT INTO reserves.region(name) VALUES
('Республика Башкортостан'),('Ханты-Мансийский автономный округ — Югра'),('Республика Татарстан');

INSERT INTO reserves.organization(name) VALUES ('Учебная компания «Север»'),('Учебная компания «Восток»');

INSERT INTO reserves.field(region_id,name,discovery_year)
SELECT r.region_id,'Учебное месторождение '||g.n, 1960 + g.n
FROM generate_series(1,8) AS g(n)
JOIN reserves.region r ON r.name = CASE WHEN g.n % 3=0 THEN 'Республика Башкортостан' WHEN g.n % 3=1 THEN 'Республика Татарстан' ELSE 'Ханты-Мансийский автономный округ — Югра' END;

INSERT INTO reserves.field_operator(field_id,organization_id,valid_from)
SELECT f.field_id, o.organization_id, DATE '2010-01-01'
FROM reserves.field f
JOIN reserves.organization o ON o.name=CASE WHEN f.field_id % 2=0 THEN 'Учебная компания «Север»' ELSE 'Учебная компания «Восток»' END;

-- История смены оператора у первого месторождения (демонстрация SCD-2).
-- У первой записи теперь период 2023-настоящее; предыдущая компания работала до 2023.
UPDATE reserves.field_operator SET valid_from = DATE '2023-01-01'
WHERE field_id = (SELECT MIN(field_id) FROM reserves.field);
INSERT INTO reserves.field_operator(field_id,organization_id,valid_from,valid_to)
SELECT f.field_id,o.organization_id,DATE '2010-01-01',DATE '2023-01-01'
FROM reserves.field f JOIN reserves.organization o ON o.name='Учебная компания «Север»'
WHERE f.field_id=(SELECT MIN(field_id) FROM reserves.field)
AND NOT EXISTS (
 SELECT 1 FROM reserves.field_operator fo WHERE fo.field_id=f.field_id AND fo.organization_id=o.organization_id
);

INSERT INTO reserves.reservoir(field_id,name)
SELECT f.field_id,'Залежь '||g.n
FROM reserves.field f CROSS JOIN generate_series(1,3) g(n);

INSERT INTO reserves.hydrocarbon_type(code,name,unit_code) VALUES
('OIL','Нефть','t'),('GAS','Газ','thousand_m3'),('COND','Конденсат','t');

INSERT INTO reserves.reserve_category(code,name) VALUES
('A','Разрабатываемые, разбуренные'),
('B1','Разрабатываемые, неразбуренные, разведанные'),
('B2','Разрабатываемые, неразбуренные, оценённые'),
('C1','Разведанные'),
('C2','Оценённые');

INSERT INTO reserves.source_document(document_number,document_date,title)
SELECT 'EDU-'||y.y::TEXT,make_date(y.y,12,31),'Учебный отчёт об оценке запасов за '||y.y
FROM generate_series(2020,2025) y(y);

INSERT INTO reserves.reserve_assessment(reservoir_id,source_document_id,as_of_date,status)
SELECT r.reservoir_id,d.source_document_id,d.document_date,'approved'
FROM reserves.reservoir r CROSS JOIN reserves.source_document d;

-- Оценки по нефти и газу для каждой залежи и года, по двум категориям.
INSERT INTO reserves.reserve_volume(reserve_assessment_id,hydrocarbon_type_id,reserve_category_id,geological_initial,recoverable_initial,recoverable_remaining)
SELECT a.reserve_assessment_id,h.hydrocarbon_type_id,c.reserve_category_id,
       (1000000 + a.reservoir_id*15000 + (EXTRACT(YEAR FROM a.as_of_date)::INT-2020)*12000) * CASE WHEN h.code='GAS' THEN 1.5 ELSE 1 END,
       (1000000 + a.reservoir_id*15000 + (EXTRACT(YEAR FROM a.as_of_date)::INT-2020)*12000) * CASE WHEN h.code='GAS' THEN 0.6 ELSE 0.35 END,
       (1000000 + a.reservoir_id*15000 + (EXTRACT(YEAR FROM a.as_of_date)::INT-2020)*12000) * CASE WHEN h.code='GAS' THEN 0.6 ELSE 0.35 END * (1-0.025*(EXTRACT(YEAR FROM a.as_of_date)::INT-2020))
FROM reserves.reserve_assessment a
CROSS JOIN reserves.hydrocarbon_type h
CROSS JOIN reserves.reserve_category c
WHERE h.code IN ('OIL','GAS') AND c.code IN ('A','C1');

-- 24 залежи * 2 вида * 72 месяцев = 3456 строк в фактовой таблице.
INSERT INTO reserves.production_record(reservoir_id,hydrocarbon_type_id,production_month,produced_quantity)
SELECT r.reservoir_id,h.hydrocarbon_type_id,gs.month,
       ROUND(((900 + (r.reservoir_id % 7)*45) * CASE WHEN h.code='GAS' THEN 1.5 ELSE 1 END * (1 + (EXTRACT(MONTH FROM gs.month)::INT % 4)*0.04))::numeric,3)
FROM reserves.reservoir r
CROSS JOIN (SELECT hydrocarbon_type_id,code FROM reserves.hydrocarbon_type WHERE code IN ('OIL','GAS')) h
CROSS JOIN generate_series(DATE '2020-01-01',DATE '2025-12-01',INTERVAL '1 month') gs(month);
