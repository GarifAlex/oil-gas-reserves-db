-- PostgreSQL 14+. Предварительная учебная модель: не промышленный баланс запасов.
CREATE SCHEMA IF NOT EXISTS reserves;
COMMENT ON SCHEMA reserves IS 'Ранний учебный прототип: запасы по залежам, месячная добыча и история операторов.';

CREATE TABLE reserves.region (
  region_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name TEXT NOT NULL UNIQUE
);

CREATE TABLE reserves.organization (
  organization_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name TEXT NOT NULL UNIQUE
);

CREATE TABLE reserves.field (
  field_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  region_id BIGINT NOT NULL REFERENCES reserves.region(region_id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  discovery_year INTEGER CHECK (discovery_year BETWEEN 1800 AND 2100),
  UNIQUE (region_id, name)
);

CREATE TABLE reserves.field_operator (
  field_operator_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  field_id BIGINT NOT NULL REFERENCES reserves.field(field_id) ON DELETE RESTRICT,
  organization_id BIGINT NOT NULL REFERENCES reserves.organization(organization_id) ON DELETE RESTRICT,
  valid_from DATE NOT NULL,
  valid_to DATE,
  CONSTRAINT ck_operator_dates CHECK (valid_to IS NULL OR valid_to > valid_from),
  UNIQUE (field_id, organization_id, valid_from)
);
CREATE UNIQUE INDEX uq_field_current_operator ON reserves.field_operator (field_id) WHERE valid_to IS NULL;

CREATE TABLE reserves.reservoir (
  reservoir_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  field_id BIGINT NOT NULL REFERENCES reserves.field(field_id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  UNIQUE (field_id, name)
);

CREATE TABLE reserves.hydrocarbon_type (
  hydrocarbon_type_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  unit_code TEXT NOT NULL,
  CONSTRAINT ck_hydrocarbon_unit CHECK (unit_code IN ('t', 'thousand_m3'))
);

CREATE TABLE reserves.reserve_category (
  reserve_category_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL
);

CREATE TABLE reserves.source_document (
  source_document_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  document_number TEXT NOT NULL,
  document_date DATE NOT NULL,
  title TEXT NOT NULL,
  UNIQUE (document_number, document_date)
);

CREATE TABLE reserves.reserve_assessment (
  reserve_assessment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reservoir_id BIGINT NOT NULL REFERENCES reserves.reservoir(reservoir_id) ON DELETE RESTRICT,
  source_document_id BIGINT NOT NULL REFERENCES reserves.source_document(source_document_id) ON DELETE RESTRICT,
  as_of_date DATE NOT NULL,
  revision_no INTEGER NOT NULL DEFAULT 1 CHECK (revision_no > 0),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'approved', 'rejected')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (reservoir_id, as_of_date, revision_no)
);

CREATE TABLE reserves.reserve_volume (
  reserve_volume_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reserve_assessment_id BIGINT NOT NULL REFERENCES reserves.reserve_assessment(reserve_assessment_id) ON DELETE RESTRICT,
  hydrocarbon_type_id SMALLINT NOT NULL REFERENCES reserves.hydrocarbon_type(hydrocarbon_type_id) ON DELETE RESTRICT,
  reserve_category_id SMALLINT NOT NULL REFERENCES reserves.reserve_category(reserve_category_id) ON DELETE RESTRICT,
  geological_initial NUMERIC(18,3) NOT NULL CHECK (geological_initial >= 0),
  recoverable_initial NUMERIC(18,3) NOT NULL CHECK (recoverable_initial >= 0),
  recoverable_remaining NUMERIC(18,3) NOT NULL CHECK (recoverable_remaining >= 0),
  CONSTRAINT ck_reserve_consistency CHECK (recoverable_remaining <= recoverable_initial AND recoverable_initial <= geological_initial),
  UNIQUE (reserve_assessment_id, hydrocarbon_type_id, reserve_category_id)
);

CREATE TABLE reserves.production_record (
  production_record_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reservoir_id BIGINT NOT NULL REFERENCES reserves.reservoir(reservoir_id) ON DELETE RESTRICT,
  hydrocarbon_type_id SMALLINT NOT NULL REFERENCES reserves.hydrocarbon_type(hydrocarbon_type_id) ON DELETE RESTRICT,
  production_month DATE NOT NULL,
  produced_quantity NUMERIC(18,3) NOT NULL CHECK (produced_quantity >= 0),
  CONSTRAINT ck_month_start CHECK (EXTRACT(DAY FROM production_month) = 1),
  UNIQUE (reservoir_id, hydrocarbon_type_id, production_month)
);

CREATE INDEX idx_reservoir_field ON reserves.reservoir (field_id);
CREATE INDEX idx_assessment_reservoir_date ON reserves.reserve_assessment (reservoir_id, as_of_date DESC, revision_no DESC) WHERE status='approved';
CREATE INDEX idx_volume_type_category ON reserves.reserve_volume (hydrocarbon_type_id, reserve_category_id);
CREATE INDEX idx_production_month_brin ON reserves.production_record USING BRIN (production_month);

COMMENT ON TABLE reserves.reserve_assessment IS 'Датированный снимок оценки запасов залежи. Версия учебной модели, статус approval не означает официальную экспертизу.';
COMMENT ON COLUMN reserves.reserve_volume.recoverable_remaining IS 'Остаточные извлекаемые запасы на дату соответствующей оценки; единица измерения определяется hydrocarbon_type.';
COMMENT ON COLUMN reserves.production_record.produced_quantity IS 'Добыча за календарный месяц; базовая единица определяется hydrocarbon_type.';
