# ER-диаграмма ранней модели reserves

Диаграмма курсовой по утверждённым выпускам приведена [отдельно](../coursework/coursework-er.md).

```mermaid
erDiagram
  region ||--o{ field : contains
  field ||--o{ reservoir : has
  field ||--o{ field_operator : operated_by
  organization ||--o{ field_operator : operates
  reservoir ||--o{ reserve_assessment : evaluated_in
  source_document ||--o{ reserve_assessment : grounds
  reserve_assessment ||--o{ reserve_volume : contains
  hydrocarbon_type ||--o{ reserve_volume : has
  reserve_category ||--o{ reserve_volume : categorized
  reservoir ||--o{ production_record : produces
  hydrocarbon_type ||--o{ production_record : measured_in
  region {
    bigint region_id PK
    text name UK
  }
  organization {
    bigint organization_id PK
    text name
  }
  field {
    bigint field_id PK
    bigint region_id FK
    text name
  }
  field_operator {
    bigint field_operator_id PK
    bigint field_id FK
    bigint organization_id FK
    date valid_from
    date valid_to
  }
  reservoir {
    bigint reservoir_id PK
    bigint field_id FK
    text name
  }
  hydrocarbon_type {
    smallint hydrocarbon_type_id PK
    text code UK
    text unit_code
  }
  reserve_category {
    smallint reserve_category_id PK
    text code UK
  }
  source_document {
    bigint source_document_id PK
    text document_number
    date document_date
  }
  reserve_assessment {
    bigint reserve_assessment_id PK
    bigint reservoir_id FK
    bigint source_document_id FK
    date as_of_date
    integer revision_no
    text status
  }
  reserve_volume {
    bigint reserve_volume_id PK
    bigint reserve_assessment_id FK
    smallint hydrocarbon_type_id FK
    smallint reserve_category_id FK
    numeric geological_initial
    numeric recoverable_initial
    numeric recoverable_remaining
  }
  production_record {
    bigint production_record_id PK
    bigint reservoir_id FK
    smallint hydrocarbon_type_id FK
    date production_month
    numeric produced_quantity
  }
```

Важная оговорка: эта диаграмма описывает сущности проекта и основные PK/FK, но не все ограничения CHECK, UNIQUE и правила сравнения дат. Источник истины для конкретных ограничений — ddl/legacy-reserves/01_schema.sql.
