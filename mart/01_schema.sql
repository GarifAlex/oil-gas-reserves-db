-- Пункт 10. История состава задаётся периодами источника. btree_gist установлен в пункте 5.
BEGIN;
CREATE SCHEMA IF NOT EXISTS mart;
COMMENT ON SCHEMA mart IS 'Учебная витрина запасов и накопленной добычи по датам состояния.';

CREATE TABLE IF NOT EXISTS mart.dim_date (
    date_key date PRIMARY KEY,
    calendar_year integer NOT NULL,
    quarter_number integer NOT NULL CHECK (quarter_number BETWEEN 1 AND 4),
    month_number integer NOT NULL CHECK (month_number BETWEEN 1 AND 12)
);

CREATE TABLE IF NOT EXISTS mart.dim_classification (
    classification_key integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    resource_code varchar(4) NOT NULL,
    resource_name varchar(100) NOT NULL,
    unit varchar(10) NOT NULL,
    category_code varchar(2) NOT NULL,
    category_name varchar(100) NOT NULL,
    UNIQUE (resource_code, category_code)
);

CREATE TABLE IF NOT EXISTS mart.dim_calc_object (
    object_key integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calc_object_no integer NOT NULL,
    object_name varchar(100) NOT NULL,
    field_id integer NOT NULL,
    field_name varchar(100) NOT NULL,
    composition integer[][] NOT NULL CHECK (cardinality(composition) > 0),
    valid_from date NOT NULL,
    valid_to date,
    is_current boolean GENERATED ALWAYS AS (valid_to IS NULL) STORED,
    CHECK (valid_to IS NULL OR valid_from < valid_to),
    EXCLUDE USING gist (field_id WITH =, calc_object_no WITH =, daterange(valid_from, valid_to, '[)') WITH &&)
);
COMMENT ON COLUMN mart.dim_calc_object.object_key IS 'Суррогатный ключ версии объекта в пределах загрузки.';
COMMENT ON COLUMN mart.dim_calc_object.composition IS 'Упорядоченные пары идентификаторов залежи и пласта.';
COMMENT ON COLUMN mart.dim_calc_object.is_current IS 'Версия с открытым концом периода.';

CREATE TABLE IF NOT EXISTS mart.fact_reserve (
    reserve_line_id integer PRIMARY KEY,
    date_key date NOT NULL REFERENCES mart.dim_date,
    object_key integer NOT NULL REFERENCES mart.dim_calc_object,
    classification_key integer NOT NULL REFERENCES mart.dim_classification,
    initial_geological numeric(20,3) NOT NULL,
    initial_recoverable numeric(20,3) NOT NULL,
    cumulative_production numeric(20,3) NOT NULL,
    remaining_geological numeric(20,3)
        GENERATED ALWAYS AS (initial_geological - cumulative_production) STORED NOT NULL,
    remaining_recoverable numeric(20,3)
        GENERATED ALWAYS AS (initial_recoverable - cumulative_production) STORED NOT NULL,
    CHECK (cumulative_production <> 'NaN'::numeric
           AND cumulative_production BETWEEN 0 AND initial_recoverable),
    CHECK (initial_geological <> 'NaN'::numeric AND initial_recoverable BETWEEN 0 AND initial_geological),
    UNIQUE (object_key, classification_key, date_key)
);
COMMENT ON TABLE mart.fact_reserve IS 'Одна оценка объекта для вида сырья, категории и даты. По времени не суммируется.';

GRANT USAGE ON SCHEMA mart TO oil_gas_reserves_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA mart TO oil_gas_reserves_reader;
COMMENT ON COLUMN mart.fact_reserve.cumulative_production IS 'Учебная накопленная добыча на дату оценки в единице сырья.';
COMMENT ON COLUMN mart.fact_reserve.remaining_geological IS 'Остаточные геологические запасы после вычета добычи.';
COMMENT ON COLUMN mart.fact_reserve.remaining_recoverable IS 'Остаточные извлекаемые запасы после вычета добычи.';

COMMIT;
