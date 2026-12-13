-- Пункт 7. Три операции из бизнес-вопросов 2 и 1. Выполнять одним скриптом.
ANALYZE reserves.calc_object, reserves.reserve_line, reserves.resource_type,
        reserves.reserve_category, reserves.field;

-- A. Найти объект по имени перед просмотром состава.
EXPLAIN (ANALYZE, BUFFERS)
SELECT field_id, calc_object_no, name FROM reserves.calc_object WHERE name = 'ПО-001-03';

-- B. Какие оценки нефти категории B1 сравнивать на 31.12.2025?
-- Коды справочников определяют два ключа, третий задан датой.
EXPLAIN (ANALYZE, BUFFERS)
SELECT l.field_id, l.calc_object_no, l.initial_recoverable
FROM reserves.reserve_line l
WHERE l.resource_type_id = (SELECT resource_type_id FROM reserves.resource_type WHERE code = 'OIL')
  AND l.category_id = (SELECT category_id FROM reserves.reserve_category WHERE code = 'B1')
  AND l.as_of_date = DATE '2025-12-31';

-- C. Каковы извлекаемые запасы на 31.12.2022 по месторождению и виду сырья?
-- Соединение с объектами и суммирование без размножения оценок по пластам.
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.field_id, l.resource_type_id, sum(l.initial_recoverable) AS total_recoverable
FROM reserves.reserve_line l
JOIN reserves.calc_object o USING (field_id, calc_object_no)
WHERE l.as_of_date = DATE '2022-12-31'
GROUP BY o.field_id, l.resource_type_id;
