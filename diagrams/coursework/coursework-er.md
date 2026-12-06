# ER-диаграмма модели утверждённых оценок и ПТД

## Концептуальная модель

```mermaid
flowchart LR
  F["Месторождение"] -->|содержит| O["Подсчётный объект"]
  F --> G["Геологическая единица"]
  R["Залежь"] --> G
  L["Пласт"] --> G
  O --> H["Состав объекта с периодом действия"]
  G --> H
  O --> S["Строка запасов"]
  V["Версия оценки<br/>Дата состояния и реквизиты ПТД"] -->|объединяет| S
  C["Вид сырья"] --> S
  U["Единица измерения"] --> C
  A["Категория запасов"] --> S
  M["Показатель запасов"] --> S
```

Запасы относятся к подсчётному объекту целиком. Состав объекта связывает его с геологическими единицами и задаёт периоды привязки.

## Логическая модель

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

Для черновика допустимо отсутствие строк. При утверждении нового выпуска проверяется наличие реквизитов и совпадение ключей с ожидаемым составом.

## Физическая модель

```mermaid
erDiagram
  field ||--o{ counting_object : field_id
  field ||--o{ geo_unit : field_id
  reservoir ||--o{ geo_unit : reservoir_id
  layer ||--o{ geo_unit : layer_id
  counting_object ||--o{ counting_object_geo : field_id_object_no
  geo_unit ||--o{ counting_object_geo : field_id_geo_unit_no
  counting_object ||--o{ reserve_snapshot : field_id_object_no
  assessment_version ||--o{ reserve_snapshot : version_id
  commodity ||--o{ reserve_snapshot : commodity_id
  unit ||--o{ commodity : unit_id
  reserve_category ||--o{ reserve_snapshot : category_id
  reserve_metric ||--o{ reserve_snapshot : metric_id

  field {
    bigint id PK
    text code UK
    text name
  }
  reservoir {
    bigint id PK
    text code UK
    text name
  }
  layer {
    bigint id PK
    text code UK
    text name
  }
  geo_unit {
    bigint field_id PK, FK
    integer geo_unit_no PK
    bigint reservoir_id FK
    bigint layer_id FK
  }
  counting_object {
    bigint field_id PK, FK
    integer object_no PK
    text code
    text name
  }
  counting_object_geo {
    bigint field_id PK, FK
    integer object_no PK, FK
    integer geo_unit_no PK, FK
    date valid_from PK
    date valid_to "NULL для открытого периода"
  }
  unit {
    smallint id PK
    text code UK
    text name
  }
  commodity {
    smallint id PK
    text code UK
    text name
    smallint unit_id FK
  }
  reserve_category {
    smallint id PK
    text code UK
    text name
  }
  reserve_metric {
    smallint id PK
    text code UK
    text name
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
    numeric quantity "Точность 22, масштаб 6"
  }
```

Уникальны комбинации `geo_unit(field_id, reservoir_id, layer_id)`, `counting_object(field_id, code)` и `assessment_version(as_of_date, version_no)`. Периоды одной пары «объект — геологическая единица» защищены `EXCLUDE`. Рабочий DDL включает [схему](../../ddl/coursework/02_coursework_schema.sql), [словарь](../../ddl/coursework/03_coursework_dictionary.sql), [правила выпуска](../../ddl/coursework/04_coursework_release_integrity.sql) и [аналитические индексы](../../ddl/coursework/05_coursework_indexes.sql).
