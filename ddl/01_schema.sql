-- Пункт 5. Схема оценок запасов и истории состава подсчётных объектов.
BEGIN;

CREATE SCHEMA IF NOT EXISTS reserves;
COMMENT ON SCHEMA reserves IS 'Учёт первоначальных запасов углеводородов по месторождениям.';
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
SET LOCAL search_path = pg_catalog, public;

CREATE TABLE IF NOT EXISTS reserves.field (
    field_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.formation (
    formation_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.reservoir (
    reservoir_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.calc_object (
    calc_object_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.calc_object_reservoir (
    calc_object_id integer NOT NULL REFERENCES reserves.calc_object (calc_object_id),
    reservoir_id integer NOT NULL REFERENCES reserves.reservoir (reservoir_id),
    formation_id integer NOT NULL REFERENCES reserves.formation (formation_id),
    valid_from date NOT NULL,
    valid_to date,
    PRIMARY KEY (calc_object_id, reservoir_id, formation_id, valid_from),
    CONSTRAINT composition_period_valid CHECK (
        isfinite(valid_from) AND
        (valid_to IS NULL OR (isfinite(valid_to) AND valid_to > valid_from))
    ),
    -- Смежные периоды разрешены. Открытый конец задаётся значением NULL.
    CONSTRAINT composition_no_overlap EXCLUDE USING gist (
        calc_object_id WITH =, reservoir_id WITH =, formation_id WITH =,
        daterange(valid_from, valid_to, '[)') WITH &&
    )
);

CREATE TABLE IF NOT EXISTS reserves.resource_type (
    resource_type_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    name text NOT NULL CHECK (name ~ '[^[:space:]]'),
    unit text NOT NULL,
    CONSTRAINT resource_type_unit CHECK (
        (code IN ('OIL', 'COND') AND unit = 'тыс. т') OR
        (code = 'GAS' AND unit = 'млн м³')
    )
);

CREATE TABLE IF NOT EXISTS reserves.reserve_category (
    category_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE CHECK (code IN ('A', 'B1', 'B2', 'C1', 'C2')),
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.reserve_line (
    reserve_line_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calc_object_id integer NOT NULL REFERENCES reserves.calc_object (calc_object_id),
    resource_type_id integer NOT NULL REFERENCES reserves.resource_type (resource_type_id),
    category_id integer NOT NULL REFERENCES reserves.reserve_category (category_id),
    as_of_date date NOT NULL CHECK (isfinite(as_of_date)),
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    CONSTRAINT reserve_line_grain UNIQUE (
        calc_object_id, resource_type_id, category_id, as_of_date
    ),
    CONSTRAINT reserve_line_amounts CHECK (
        geological <> 'NaN'::numeric AND recoverable <> 'NaN'::numeric
        AND geological >= 0 AND recoverable >= 0 AND recoverable <= geological
    )
);

-- При обновлении удаляем только прежние проверки проекта, без CASCADE.
DROP TRIGGER IF EXISTS check_composition_field ON reserves.calc_object_reservoir;
DROP TRIGGER IF EXISTS guard_object_field ON reserves.calc_object;
DROP TRIGGER IF EXISTS guard_reservoir_field ON reserves.reservoir;
DROP TRIGGER IF EXISTS guard_resource ON reserves.resource_type;
DROP TRIGGER IF EXISTS guard_category ON reserves.reserve_category;
DROP TRIGGER IF EXISTS check_line_composition ON reserves.reserve_line;
DROP TRIGGER IF EXISTS composition_covers_lines ON reserves.calc_object_reservoir;
DROP TRIGGER IF EXISTS check_empty_composition ON reserves.calc_object_reservoir;
DROP FUNCTION IF EXISTS reserves.check_composition_field();
DROP FUNCTION IF EXISTS reserves.guard_reference_change();
DROP FUNCTION IF EXISTS reserves.check_line_composition();
DROP FUNCTION IF EXISTS reserves.check_remaining_composition();
DROP FUNCTION IF EXISTS reserves.check_empty_composition();

COMMENT ON TABLE reserves.field IS 'Месторождения углеводородов.';
COMMENT ON COLUMN reserves.field.field_id IS 'Идентификатор месторождения.';
COMMENT ON COLUMN reserves.field.name IS 'Наименование месторождения.';

COMMENT ON TABLE reserves.formation IS 'Пласты, участвующие в составе подсчётных объектов.';
COMMENT ON COLUMN reserves.formation.formation_id IS 'Идентификатор пласта.';
COMMENT ON COLUMN reserves.formation.name IS 'Наименование или обозначение пласта.';

COMMENT ON TABLE reserves.reservoir IS 'Залежи углеводородов по месторождениям.';
COMMENT ON COLUMN reserves.reservoir.reservoir_id IS 'Идентификатор залежи.';
COMMENT ON COLUMN reserves.reservoir.field_id IS 'Месторождение, к которому относится залежь.';
COMMENT ON COLUMN reserves.reservoir.name IS 'Наименование залежи.';

COMMENT ON TABLE reserves.calc_object IS 'Подсчётные объекты, по которым ведётся учёт запасов.';
COMMENT ON COLUMN reserves.calc_object.calc_object_id IS 'Идентификатор подсчётного объекта.';
COMMENT ON COLUMN reserves.calc_object.field_id IS 'Месторождение подсчётного объекта.';
COMMENT ON COLUMN reserves.calc_object.name IS 'Наименование подсчётного объекта.';

COMMENT ON TABLE reserves.calc_object_reservoir IS 'История участия пар «залежь — пласт» в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_reservoir.calc_object_id IS 'Объект, в состав которого включена пара.';
COMMENT ON COLUMN reserves.calc_object_reservoir.reservoir_id IS 'Залежь в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_reservoir.formation_id IS 'Пласт, с которым связана залежь в данном объекте.';
COMMENT ON COLUMN reserves.calc_object_reservoir.valid_from IS 'Первый день действия пары в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_reservoir.valid_to IS 'Первый день вне периода. NULL означает открытый конец.';

COMMENT ON TABLE reserves.resource_type IS 'Виды углеводородного сырья и единицы учёта запасов.';
COMMENT ON COLUMN reserves.resource_type.resource_type_id IS 'Идентификатор вида сырья.';
COMMENT ON COLUMN reserves.resource_type.code IS 'Код вида сырья OIL, GAS или COND.';
COMMENT ON COLUMN reserves.resource_type.name IS 'Наименование вида сырья.';
COMMENT ON COLUMN reserves.resource_type.unit IS 'Тысячи тонн для нефти и конденсата, миллионы кубических метров для газа.';

COMMENT ON TABLE reserves.reserve_category IS 'Категории запасов, принятые в учебной модели.';
COMMENT ON COLUMN reserves.reserve_category.category_id IS 'Идентификатор категории запасов.';
COMMENT ON COLUMN reserves.reserve_category.code IS 'Код категории A, B1, B2, C1 или C2 латинскими буквами.';
COMMENT ON COLUMN reserves.reserve_category.name IS 'Наименование категории запасов.';

COMMENT ON TABLE reserves.reserve_line IS 'Одна оценка по объекту, виду сырья, категории и дате состояния.';
COMMENT ON COLUMN reserves.reserve_line.reserve_line_id IS 'Идентификатор оценки запасов.';
COMMENT ON COLUMN reserves.reserve_line.calc_object_id IS 'Объект в целом, без распределения запасов по пластам.';
COMMENT ON COLUMN reserves.reserve_line.resource_type_id IS 'Вид сырья, определяющий единицу обоих показателей.';
COMMENT ON COLUMN reserves.reserve_line.category_id IS 'Категория запасов в данной оценке.';
COMMENT ON COLUMN reserves.reserve_line.as_of_date IS 'Дата, на которую приведена оценка запасов.';
COMMENT ON COLUMN reserves.reserve_line.geological IS 'Первоначальные геологические запасы в единице вида сырья.';
COMMENT ON COLUMN reserves.reserve_line.recoverable IS 'Первоначальные извлекаемые запасы в той же единице.';

COMMIT;
