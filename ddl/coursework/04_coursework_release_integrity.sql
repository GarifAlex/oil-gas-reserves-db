BEGIN;

CREATE SCHEMA IF NOT EXISTS source;
COMMENT ON SCHEMA source IS 'Исходные ведомости и ожидаемый состав новых выпусков запасов.';

CREATE TABLE source.assessment_expected_position (
  version_id bigint REFERENCES coursework.assessment_version,
  field_id bigint,
  object_no integer,
  commodity_id smallint REFERENCES coursework.commodity,
  category_id smallint REFERENCES coursework.reserve_category,
  metric_id smallint REFERENCES coursework.reserve_metric,
  PRIMARY KEY (version_id, field_id, object_no, commodity_id, category_id, metric_id),
  FOREIGN KEY (field_id, object_no) REFERENCES coursework.counting_object
);
COMMENT ON TABLE source.assessment_expected_position IS 'Ожидаемые ключи позиций из ведомости охвата. Загружаются до утверждения новых выпусков.';

CREATE TRIGGER guard_expected_position_change
BEFORE INSERT OR UPDATE OR DELETE ON source.assessment_expected_position
FOR EACH ROW EXECUTE FUNCTION coursework.guard_snapshot_change();

CREATE FUNCTION coursework.require_complete_assessment() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM source.assessment_expected_position e WHERE e.version_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'Для выпуска % отсутствует ведомость ожидаемых позиций', NEW.id
      USING ERRCODE = 'check_violation', CONSTRAINT = 'assessment_expected_positions_required';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM (SELECT * FROM source.assessment_expected_position WHERE version_id = NEW.id) e
    FULL JOIN (SELECT * FROM coursework.reserve_snapshot WHERE version_id = NEW.id) s
      USING (version_id, field_id, object_no, commodity_id, category_id, metric_id)
    WHERE e.version_id IS NULL OR s.version_id IS NULL
  ) THEN
    RAISE EXCEPTION 'Строки выпуска % не совпадают с ожидаемыми позициями', NEW.id
      USING ERRCODE = 'check_violation', CONSTRAINT = 'assessment_expected_positions_match';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER require_complete_assessment
BEFORE UPDATE OF status ON coursework.assessment_version
FOR EACH ROW WHEN (OLD.status = 'DRAFT' AND NEW.status = 'APPROVED')
EXECUTE FUNCTION coursework.require_complete_assessment();

CREATE FUNCTION coursework.reject_unit_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Каноническая единица и её код неизменяемы'
    USING ERRCODE = 'check_violation', CONSTRAINT = 'canonical_unit_immutable';
END;
$$;

CREATE TRIGGER guard_commodity_unit
BEFORE UPDATE OF unit_id ON coursework.commodity
FOR EACH ROW WHEN (OLD.unit_id IS DISTINCT FROM NEW.unit_id)
EXECUTE FUNCTION coursework.reject_unit_change();

CREATE TRIGGER guard_unit_code
BEFORE UPDATE OF code ON coursework.unit
FOR EACH ROW WHEN (OLD.code IS DISTINCT FROM NEW.code)
EXECUTE FUNCTION coursework.reject_unit_change();

COMMIT;
