BEGIN;

-- Словарь данных и проверки текста из курсовой.
ALTER TABLE coursework.field
  ADD CONSTRAINT field_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT field_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.reservoir
  ADD CONSTRAINT reservoir_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT reservoir_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.layer
  ADD CONSTRAINT layer_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT layer_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.counting_object
  ADD CONSTRAINT counting_object_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT counting_object_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.unit
  ADD CONSTRAINT unit_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT unit_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.commodity
  ADD CONSTRAINT commodity_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT commodity_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.reserve_category
  ADD CONSTRAINT reserve_category_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT reserve_category_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.reserve_metric
  ADD CONSTRAINT reserve_metric_code_not_blank CHECK (btrim(code) <> ''),
  ADD CONSTRAINT reserve_metric_name_not_blank CHECK (btrim(name) <> '');

ALTER TABLE coursework.assessment_version
  ADD CONSTRAINT assessment_version_document_ref_not_blank CHECK (btrim(document_ref) <> '');

COMMENT ON TABLE coursework.field IS
  'Справочник месторождений.';
COMMENT ON COLUMN coursework.field.id IS
  'Внутренний идентификатор месторождения.';
COMMENT ON COLUMN coursework.field.code IS
  'Уникальный код месторождения в учебной базе. Формат кода согласуется при загрузке.';
COMMENT ON COLUMN coursework.field.name IS
  'Полное наименование из справочника месторождений.';
COMMENT ON TABLE coursework.reservoir IS
  'Справочник залежей.';
COMMENT ON COLUMN coursework.reservoir.id IS
  'Внутренний идентификатор залежи.';
COMMENT ON COLUMN coursework.reservoir.code IS
  'Уникальный код залежи в учебной базе.';
COMMENT ON COLUMN coursework.reservoir.name IS
  'Полное наименование залежи из справочника.';
COMMENT ON TABLE coursework.layer IS
  'Справочник пластов.';
COMMENT ON COLUMN coursework.layer.id IS
  'Внутренний идентификатор пласта.';
COMMENT ON COLUMN coursework.layer.code IS
  'Уникальный код пласта в учебной базе.';
COMMENT ON COLUMN coursework.layer.name IS
  'Полное наименование пласта из справочника.';
COMMENT ON TABLE coursework.geo_unit IS
  'Уникальное сочетание месторождения, залежи и пласта.';
COMMENT ON COLUMN coursework.geo_unit.field_id IS
  'Ссылка на месторождение.';
COMMENT ON COLUMN coursework.geo_unit.geo_unit_no IS
  'Положительный номер геологической единицы в пределах месторождения.';
COMMENT ON COLUMN coursework.geo_unit.reservoir_id IS
  'Ссылка на залежь.';
COMMENT ON COLUMN coursework.geo_unit.layer_id IS
  'Ссылка на пласт.';
COMMENT ON TABLE coursework.counting_object IS
  'Справочник объектов, по которым ведётся учебный учёт запасов.';
COMMENT ON COLUMN coursework.counting_object.field_id IS
  'Ссылка на месторождение подсчётного объекта.';
COMMENT ON COLUMN coursework.counting_object.object_no IS
  'Положительный номер объекта в пределах месторождения.';
COMMENT ON COLUMN coursework.counting_object.code IS
  'Код объекта, уникальный внутри месторождения.';
COMMENT ON COLUMN coursework.counting_object.name IS
  'Полное наименование подсчётного объекта.';
COMMENT ON TABLE coursework.counting_object_geo IS
  'Периоды связи объектов с геологическими единицами.';
COMMENT ON COLUMN coursework.counting_object_geo.field_id IS
  'Общее месторождение обеих сторон связи.';
COMMENT ON COLUMN coursework.counting_object_geo.object_no IS
  'Номер подсчётного объекта в этом месторождении.';
COMMENT ON COLUMN coursework.counting_object_geo.geo_unit_no IS
  'Номер геологической единицы в этом месторождении.';
COMMENT ON COLUMN coursework.counting_object_geo.valid_from IS
  'Дата начала действия связи включительно.';
COMMENT ON COLUMN coursework.counting_object_geo.valid_to IS
  'Дата окончания действия исключительно. NULL означает открытый период.';
COMMENT ON TABLE coursework.unit IS
  'Справочник канонических единиц хранения количества.';
COMMENT ON COLUMN coursework.unit.id IS
  'Внутренний идентификатор единицы измерения.';
COMMENT ON COLUMN coursework.unit.code IS
  'Уникальный код единицы. Конкретный код устанавливается при загрузке.';
COMMENT ON COLUMN coursework.unit.name IS
  'Наименование или обозначение единицы измерения.';
COMMENT ON TABLE coursework.commodity IS
  'Справочник видов углеводородов с канонической единицей каждого вида.';
COMMENT ON COLUMN coursework.commodity.id IS
  'Внутренний идентификатор вида сырья.';
COMMENT ON COLUMN coursework.commodity.code IS
  'Уникальный код вида сырья из согласованного справочника.';
COMMENT ON COLUMN coursework.commodity.name IS
  'Наименование вида сырья, указанное в справочнике.';
COMMENT ON COLUMN coursework.commodity.unit_id IS
  'Ссылка на каноническую единицу количества для вида сырья.';
COMMENT ON TABLE coursework.reserve_category IS
  'Категории запасов выбранной системы классификации.';
COMMENT ON COLUMN coursework.reserve_category.id IS
  'Внутренний идентификатор категории запасов.';
COMMENT ON COLUMN coursework.reserve_category.code IS
  'Уникальный код категории из согласованной классификации.';
COMMENT ON COLUMN coursework.reserve_category.name IS
  'Наименование категории из той же классификации.';
COMMENT ON TABLE coursework.reserve_metric IS
  'Справочник смысла числового значения в строке запасов.';
COMMENT ON COLUMN coursework.reserve_metric.id IS
  'Внутренний идентификатор показателя запасов.';
COMMENT ON COLUMN coursework.reserve_metric.code IS
  'Уникальный код показателя запасов.';
COMMENT ON COLUMN coursework.reserve_metric.name IS
  'Наименование показателя, определяющее смысл количества.';
COMMENT ON TABLE coursework.assessment_version IS
  'Отчётная дата, номер версии и реквизиты документов для всего выпуска.';
COMMENT ON COLUMN coursework.assessment_version.id IS
  'Внутренний идентификатор версии оценки.';
COMMENT ON COLUMN coursework.assessment_version.as_of_date IS
  'Дата состояния запасов для общего выпуска по согласованному охвату.';
COMMENT ON COLUMN coursework.assessment_version.version_no IS
  'Положительный номер версии в пределах даты состояния.';
COMMENT ON COLUMN coursework.assessment_version.status IS
  'Статус учебной версии: DRAFT или APPROVED.';
COMMENT ON COLUMN coursework.assessment_version.document_ref IS
  'Реквизиты документа об утверждении оценки. Обязательны для APPROVED.';
COMMENT ON COLUMN coursework.assessment_version.approved_on IS
  'Дата утверждения версии. Обязательна для APPROVED.';
COMMENT ON COLUMN coursework.assessment_version.ptd_ref IS
  'Номер и редакция ПТД, если документ указан для всей версии.';
COMMENT ON TABLE coursework.reserve_snapshot IS
  'Количество запасов для сочетания версии, объекта, сырья, категории и показателя.';
COMMENT ON COLUMN coursework.reserve_snapshot.version_id IS
  'Ссылка на версию оценки.';
COMMENT ON COLUMN coursework.reserve_snapshot.field_id IS
  'Месторождение подсчётного объекта, первая часть составного FK.';
COMMENT ON COLUMN coursework.reserve_snapshot.object_no IS
  'Номер подсчётного объекта, вторая часть составного FK.';
COMMENT ON COLUMN coursework.reserve_snapshot.commodity_id IS
  'Ссылка на вид сырья.';
COMMENT ON COLUMN coursework.reserve_snapshot.category_id IS
  'Ссылка на категорию запасов.';
COMMENT ON COLUMN coursework.reserve_snapshot.metric_id IS
  'Ссылка на показатель запасов.';
COMMENT ON COLUMN coursework.reserve_snapshot.quantity IS
  'Неотрицательное количество в канонической единице вида сырья. Ноль хранится явно.';

COMMIT;
