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

-- Блокировки родительских строк действуют до конца транзакции.
-- Связь нельзя создать одновременно со сменой месторождения у её участников.
CREATE OR REPLACE FUNCTION reserves.check_composition_field() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, reserves AS $$
DECLARE
    object_field integer;
    reservoir_field integer;
BEGIN
    SELECT o.field_id, r.field_id INTO object_field, reservoir_field
    FROM calc_object o CROSS JOIN reservoir r
    WHERE o.calc_object_id = NEW.calc_object_id AND r.reservoir_id = NEW.reservoir_id
    FOR SHARE OF o, r;

    IF object_field <> reservoir_field THEN
        RAISE EXCEPTION 'Объект % и залежь % относятся к разным месторождениям',
            NEW.calc_object_id, NEW.reservoir_id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'composition_same_field';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER check_composition_field
AFTER INSERT OR UPDATE OF calc_object_id, reservoir_id ON reserves.calc_object_reservoir
FOR EACH ROW EXECUTE FUNCTION reserves.check_composition_field();

-- Пока на запись нет ссылок, её можно исправить. После использования
-- изменение принадлежности или кода исказило бы ранее сохранённую историю.
CREATE OR REPLACE FUNCTION reserves.guard_reference_change() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, reserves AS $$
DECLARE
    in_use boolean;
BEGIN
    CASE TG_TABLE_NAME
        WHEN 'calc_object' THEN
            in_use := EXISTS (SELECT 1 FROM calc_object_reservoir
                              WHERE calc_object_id = OLD.calc_object_id);
        WHEN 'reservoir' THEN
            in_use := EXISTS (SELECT 1 FROM calc_object_reservoir
                              WHERE reservoir_id = OLD.reservoir_id);
        WHEN 'resource_type' THEN
            in_use := EXISTS (SELECT 1 FROM reserve_line
                              WHERE resource_type_id = OLD.resource_type_id);
        WHEN 'reserve_category' THEN
            in_use := EXISTS (SELECT 1 FROM reserve_line WHERE category_id = OLD.category_id);
    END CASE;

    IF in_use THEN
        RAISE EXCEPTION 'Изменение в % нарушит смысл связанных записей', TG_TABLE_NAME
            USING ERRCODE = 'check_violation', CONSTRAINT = 'reference_in_use';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER guard_object_field
BEFORE UPDATE OF field_id ON reserves.calc_object
FOR EACH ROW WHEN (OLD.field_id IS DISTINCT FROM NEW.field_id)
EXECUTE FUNCTION reserves.guard_reference_change();

CREATE OR REPLACE TRIGGER guard_reservoir_field
BEFORE UPDATE OF field_id ON reserves.reservoir
FOR EACH ROW WHEN (OLD.field_id IS DISTINCT FROM NEW.field_id)
EXECUTE FUNCTION reserves.guard_reference_change();

CREATE OR REPLACE TRIGGER guard_resource
BEFORE UPDATE OF code, unit ON reserves.resource_type
FOR EACH ROW WHEN (OLD.code IS DISTINCT FROM NEW.code OR OLD.unit IS DISTINCT FROM NEW.unit)
EXECUTE FUNCTION reserves.guard_reference_change();

CREATE OR REPLACE TRIGGER guard_category
BEFORE UPDATE OF code ON reserves.reserve_category
FOR EACH ROW WHEN (OLD.code IS DISTINCT FROM NEW.code)
EXECUTE FUNCTION reserves.guard_reference_change();

-- Оценка требует хотя бы одной действующей пары на дату состояния.
-- Несколько оценок одного объекта могут одновременно брать FOR SHARE.
CREATE OR REPLACE FUNCTION reserves.check_line_composition() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, reserves AS $$
BEGIN
    PERFORM 1 FROM calc_object WHERE calc_object_id = NEW.calc_object_id FOR SHARE;
    PERFORM 1 FROM resource_type WHERE resource_type_id = NEW.resource_type_id FOR SHARE;
    PERFORM 1 FROM reserve_category WHERE category_id = NEW.category_id FOR SHARE;

    IF NOT EXISTS (
        SELECT 1 FROM calc_object_reservoir c
        WHERE c.calc_object_id = NEW.calc_object_id
          AND daterange(c.valid_from, c.valid_to, '[)') @> NEW.as_of_date
    ) THEN
        RAISE EXCEPTION 'У объекта % нет состава на дату %', NEW.calc_object_id, NEW.as_of_date
            USING ERRCODE = 'check_violation', CONSTRAINT = 'line_requires_composition';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER check_line_composition
AFTER INSERT OR UPDATE OF calc_object_id, resource_type_id, category_id, as_of_date
ON reserves.reserve_line
FOR EACH ROW EXECUTE FUNCTION reserves.check_line_composition();

-- Проверяем старый объект и при переносе пары в другой объект.
-- Отложенная проверка позволяет заменить состав в одной транзакции.
CREATE OR REPLACE FUNCTION reserves.check_remaining_composition() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, reserves AS $$
BEGIN
    PERFORM 1 FROM calc_object WHERE calc_object_id = OLD.calc_object_id FOR UPDATE;
    IF EXISTS (
        SELECT 1 FROM reserve_line l
        WHERE l.calc_object_id = OLD.calc_object_id
          AND NOT EXISTS (
              SELECT 1 FROM calc_object_reservoir c
              WHERE c.calc_object_id = l.calc_object_id
                AND daterange(c.valid_from, c.valid_to, '[)') @> l.as_of_date
          )
    ) THEN
        RAISE EXCEPTION 'Изменение состава оставляет оценку объекта % без действующей пары',
            OLD.calc_object_id
            USING ERRCODE = 'check_violation', CONSTRAINT = 'composition_covers_lines';
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS composition_covers_lines ON reserves.calc_object_reservoir;
CREATE CONSTRAINT TRIGGER composition_covers_lines
AFTER UPDATE OR DELETE ON reserves.calc_object_reservoir
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION reserves.check_remaining_composition();

-- TRUNCATE обходит построчные триггеры.
CREATE OR REPLACE FUNCTION reserves.check_empty_composition() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, reserves AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM reserve_line) THEN
        RAISE EXCEPTION 'При наличии оценок нельзя очистить состав всех объектов'
            USING ERRCODE = 'check_violation', CONSTRAINT = 'composition_covers_lines';
    END IF;
    RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER check_empty_composition
AFTER TRUNCATE ON reserves.calc_object_reservoir
FOR EACH STATEMENT EXECUTE FUNCTION reserves.check_empty_composition();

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
