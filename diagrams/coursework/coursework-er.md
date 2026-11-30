# ER-диаграмма модели утверждённых оценок и ПТД

```mermaid
erDiagram
  field ||--o{ geo_unit : включает
  reservoir ||--o{ geo_unit : входит
  layer ||--o{ geo_unit : входит
  field ||--o{ counting_object : содержит
  counting_object ||--o{ counting_object_geo : имеет_состав
  geo_unit ||--o{ counting_object_geo : входит_в_состав
  counting_object ||--o{ reserve_snapshot : учитывается
  assessment_version ||--o{ reserve_snapshot : содержит
  commodity ||--o{ reserve_snapshot : классифицирует_сырьё
  unit ||--o{ commodity : задаёт_единицу
  reserve_category ||--o{ reserve_snapshot : классифицирует_запас
  reserve_metric ||--o{ reserve_snapshot : задаёт_показатель

  counting_object_geo {
    bigint field_id PK, FK
    integer object_no PK, FK
    integer geo_unit_no PK, FK
    date valid_from PK
    date valid_to
  }
  assessment_version {
    bigint id PK
    date as_of_date
    integer version_no
    text status
    text document_ref
    date approved_on
    text ptd_ref
  }
  reserve_snapshot {
    bigint version_id PK, FK
    bigint field_id PK, FK
    integer object_no PK, FK
    smallint commodity_id PK, FK
    smallint category_id PK, FK
    smallint metric_id PK, FK
    numeric quantity
  }
```

Для черновика допустимо отсутствие строк, перед утверждением требуется загрузить выпуск. Составные внешние ключи, уникальность и правила периодов приведены в [базовом DDL](../../ddl/coursework/02_coursework_schema.sql). Описание каждого поля и проверки непустых текстовых значений добавляет [DDL словаря данных](../../ddl/coursework/03_coursework_dictionary.sql).
