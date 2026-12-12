-- Пункт 7. Три операции из бизнес-вопросов 2 и 1. Выполнять одним скриптом.
ANALYZE reserves.calc_object, reserves.reserve_line, reserves.resource_type,
        reserves.reserve_category, reserves.field;

-- A. Какие объекты относятся к месторождению УЧ-080? Отбор по внешнему ключу.
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.calc_object_id, o.name
FROM reserves.calc_object o
WHERE o.field_id = (
    SELECT f.field_id FROM reserves.field f WHERE f.name = 'УЧ-080 Средне-Степное'
);

-- B. Какие оценки нефти категории B1 сравнивать на 31.12.2025?
-- Коды справочников определяют два ключа, третий задан датой.
EXPLAIN (ANALYZE, BUFFERS)
SELECT l.calc_object_id, l.recoverable
FROM reserves.reserve_line l
WHERE l.resource_type_id = (SELECT resource_type_id FROM reserves.resource_type WHERE code = 'OIL')
  AND l.category_id = (SELECT category_id FROM reserves.reserve_category WHERE code = 'B1')
  AND l.as_of_date = DATE '2025-12-31';

-- C. Каковы извлекаемые запасы на 31.12.2022 по месторождению и виду сырья?
-- Соединение с объектами и суммирование без размножения оценок по пластам.
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.field_id, l.resource_type_id, sum(l.recoverable) AS total_recoverable
FROM reserves.reserve_line l
JOIN reserves.calc_object o USING (calc_object_id)
WHERE l.as_of_date = DATE '2022-12-31'
GROUP BY o.field_id, l.resource_type_id;
