-- Справочники для схемы reserves. Существующие записи сохраняются.
BEGIN;

INSERT INTO reserves.resource_type (code, name, unit)
VALUES ('OIL', 'Нефть', 'тыс. т'),
       ('GAS', 'Газ', 'млн м³'),
       ('COND', 'Газовый конденсат', 'тыс. т')
ON CONFLICT (code) DO NOTHING;

INSERT INTO reserves.reserve_category (code, name)
VALUES ('A', 'Категория A'),
       ('B1', 'Категория B1'),
       ('B2', 'Категория B2'),
       ('C1', 'Категория C1'),
       ('C2', 'Категория C2')
ON CONFLICT (code) DO NOTHING;

COMMIT;
