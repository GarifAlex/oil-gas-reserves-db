-- Пункт 5. Схема оценок запасов и истории состава подсчётных объектов.
BEGIN;

CREATE SCHEMA IF NOT EXISTS reserves;
COMMENT ON SCHEMA reserves IS 'Учёт начальных запасов, накопленной добычи и остатков по месторождениям.';
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
SET LOCAL search_path = pg_catalog, public;

CREATE TABLE IF NOT EXISTS reserves.field (
    field_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name varchar(100) NOT NULL CHECK (name ~ '[^[:space:]]')
);

-- Локальный номер имеет смысл только в пределах месторождения.
CREATE TABLE IF NOT EXISTS reserves.formation (
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    formation_no integer NOT NULL,
    name varchar(100) NOT NULL CHECK (name ~ '[^[:space:]]'),
    PRIMARY KEY (field_id, formation_no)
);

CREATE TABLE IF NOT EXISTS reserves.reservoir (
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    reservoir_no integer NOT NULL,
    name varchar(100) NOT NULL CHECK (name ~ '[^[:space:]]'),
    PRIMARY KEY (field_id, reservoir_no)
);

CREATE TABLE IF NOT EXISTS reserves.calc_object (
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    calc_object_no integer NOT NULL,
    name varchar(100) NOT NULL CHECK (name ~ '[^[:space:]]'),
    PRIMARY KEY (field_id, calc_object_no)
);

CREATE TABLE IF NOT EXISTS reserves.calc_object_composition (
    field_id integer NOT NULL,
    calc_object_no integer NOT NULL,
    reservoir_no integer NOT NULL,
    formation_no integer NOT NULL,
    valid_from date NOT NULL,
    valid_to date,
    PRIMARY KEY (field_id, calc_object_no, reservoir_no, formation_no, valid_from),
    FOREIGN KEY (field_id, calc_object_no) REFERENCES reserves.calc_object,
    FOREIGN KEY (field_id, reservoir_no) REFERENCES reserves.reservoir,
    FOREIGN KEY (field_id, formation_no) REFERENCES reserves.formation,
    CONSTRAINT composition_period_valid CHECK (
        isfinite(valid_from) AND
        (valid_to IS NULL OR (isfinite(valid_to) AND valid_to > valid_from))
    ),
    -- Смежные периоды разрешены. Открытый конец задаётся значением NULL.
    CONSTRAINT composition_no_overlap EXCLUDE USING gist (
        field_id WITH =, calc_object_no WITH =, reservoir_no WITH =, formation_no WITH =,
        daterange(valid_from, valid_to, '[)') WITH &&
    )
);

CREATE TABLE IF NOT EXISTS reserves.resource_type (
    resource_type_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code varchar(4) NOT NULL UNIQUE,
    name varchar(100) NOT NULL CHECK (name ~ '[^[:space:]]'),
    unit varchar(10) NOT NULL,
    CONSTRAINT resource_type_unit CHECK (
        (code IN ('OIL', 'COND') AND unit = 'тыс. т') OR
        (code = 'GAS' AND unit = 'млн м³')
    )
);

CREATE TABLE IF NOT EXISTS reserves.reserve_category (
    category_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code varchar(2) NOT NULL UNIQUE CHECK (code IN ('A', 'B1', 'B2', 'C1', 'C2')),
    name varchar(100) NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.reserve_line (
    reserve_line_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    field_id integer NOT NULL,
    calc_object_no integer NOT NULL,
    resource_type_id integer NOT NULL REFERENCES reserves.resource_type (resource_type_id),
    category_id integer NOT NULL REFERENCES reserves.reserve_category (category_id),
    as_of_date date NOT NULL CHECK (isfinite(as_of_date)),
    initial_geological numeric(20,3) NOT NULL,
    initial_recoverable numeric(20,3) NOT NULL,
    cumulative_production numeric(20,3) NOT NULL,
    CHECK (cumulative_production <> 'NaN'::numeric
           AND cumulative_production BETWEEN 0 AND initial_recoverable),
    FOREIGN KEY (field_id, calc_object_no) REFERENCES reserves.calc_object,
    CONSTRAINT reserve_line_grain UNIQUE (
        field_id, calc_object_no, resource_type_id, category_id, as_of_date
    ),
    CONSTRAINT reserve_line_amounts CHECK (
        initial_geological <> 'NaN'::numeric AND initial_recoverable <> 'NaN'::numeric
        AND initial_geological >= 0 AND initial_recoverable >= 0 AND initial_recoverable <= initial_geological
    )
);

COMMENT ON TABLE reserves.field IS 'Месторождения углеводородов.';
COMMENT ON COLUMN reserves.field.field_id IS 'Идентификатор месторождения.';
COMMENT ON COLUMN reserves.field.name IS 'Наименование месторождения.';

COMMENT ON TABLE reserves.formation IS 'Пласты, участвующие в составе подсчётных объектов.';
COMMENT ON COLUMN reserves.formation.field_id IS 'Месторождение, в котором действуют локальные номера.';
COMMENT ON COLUMN reserves.formation.formation_no IS 'Номер пласта внутри месторождения.';
COMMENT ON COLUMN reserves.formation.name IS 'Наименование или обозначение пласта.';

COMMENT ON TABLE reserves.reservoir IS 'Залежи углеводородов по месторождениям.';
COMMENT ON COLUMN reserves.reservoir.reservoir_no IS 'Номер залежи внутри месторождения.';
COMMENT ON COLUMN reserves.reservoir.field_id IS 'Месторождение, к которому относится залежь.';
COMMENT ON COLUMN reserves.reservoir.name IS 'Наименование залежи.';

COMMENT ON TABLE reserves.calc_object IS 'Подсчётные объекты, по которым ведётся учёт запасов.';
COMMENT ON COLUMN reserves.calc_object.calc_object_no IS 'Номер подсчётного объекта внутри месторождения.';
COMMENT ON COLUMN reserves.calc_object.field_id IS 'Месторождение подсчётного объекта.';
COMMENT ON COLUMN reserves.calc_object.name IS 'Наименование подсчётного объекта.';

COMMENT ON TABLE reserves.calc_object_composition IS 'История участия пар «залежь — пласт» в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_composition.field_id IS 'Месторождение, в котором действуют локальные номера.';
COMMENT ON COLUMN reserves.calc_object_composition.calc_object_no IS 'Объект, в состав которого включена пара.';
COMMENT ON COLUMN reserves.calc_object_composition.reservoir_no IS 'Залежь в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_composition.formation_no IS 'Пласт, с которым связана залежь в данном объекте.';
COMMENT ON COLUMN reserves.calc_object_composition.valid_from IS 'Первый день действия пары в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_composition.valid_to IS 'Первый день вне периода. NULL означает открытый конец.';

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
COMMENT ON COLUMN reserves.reserve_line.field_id IS 'Месторождение, в котором действуют локальные номера.';
COMMENT ON COLUMN reserves.reserve_line.reserve_line_id IS 'Идентификатор оценки запасов.';
COMMENT ON COLUMN reserves.reserve_line.calc_object_no IS 'Объект в целом, без распределения запасов по пластам.';
COMMENT ON COLUMN reserves.reserve_line.resource_type_id IS 'Вид сырья, определяющий единицу запасов и накопленной добычи.';
COMMENT ON COLUMN reserves.reserve_line.category_id IS 'Категория запасов в данной оценке.';
COMMENT ON COLUMN reserves.reserve_line.as_of_date IS 'Дата, на которую приведена оценка запасов.';
COMMENT ON COLUMN reserves.reserve_line.initial_geological IS 'Первоначальные геологические запасы в единице вида сырья.';
COMMENT ON COLUMN reserves.reserve_line.initial_recoverable IS 'Первоначальные извлекаемые запасы в той же единице.';

COMMENT ON COLUMN reserves.reserve_line.cumulative_production IS 'Учебная накопленная добыча на дату оценки в единице сырья.';
CREATE OR REPLACE VIEW reserves.reserve_balance AS
SELECT l.*,
       (initial_geological - cumulative_production)::numeric(20,3) AS remaining_geological,
       (initial_recoverable - cumulative_production)::numeric(20,3) AS remaining_recoverable
FROM reserves.reserve_line l;
COMMENT ON VIEW reserves.reserve_balance IS 'Начальные запасы, добыча и остатки на дату оценки.';
COMMENT ON COLUMN reserves.reserve_balance.remaining_geological IS 'Остаточные геологические запасы после вычета добычи.';
COMMENT ON COLUMN reserves.reserve_balance.remaining_recoverable IS 'Остаточные извлекаемые запасы после вычета добычи.';

COMMIT;
