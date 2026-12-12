-- Снимок отражает состояние запасов на состоявшуюся отчётную дату.
BEGIN;

ALTER TABLE coursework.assessment_version
  ADD CONSTRAINT assessment_version_approval_not_before_as_of
  CHECK (status <> 'APPROVED' OR approved_on >= as_of_date);

COMMENT ON CONSTRAINT assessment_version_approval_not_before_as_of
  ON coursework.assessment_version IS
  'Дата утверждения оценки не раньше даты состояния запасов. К дате утверждения ПТД правило не относится.';

COMMIT;
