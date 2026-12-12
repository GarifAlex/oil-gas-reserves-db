# 3. Концептуальная, логическая и физическая модели

## Концептуальная модель данных (КМД)

```mermaid
erDiagram
  company ||--o{ field : закреплена_за
  field ||--o{ calc_object : содержит
  formation ||--o{ calc_object : включает
  calc_object ||--o{ reserve_line : имеет
  resource_type ||--o{ reserve_line : характеризует
  reserve_category ||--o{ reserve_line : классифицирует
  calc_object ||--o| calc_params_oil : имеет
  calc_object ||--o| calc_params_gas : имеет
  calc_object ||--o| calc_params_condensate : имеет
```

Диаграмма показывает десять сущностей и их связи без атрибутов. Обозначение `||` означает ровно одну запись, `o{` — от нуля до многих, `o|` — ноль или одну запись. Наличие набора параметров соответствующего вида для объекта необязательно.

## Логическая модель данных (ЛМД)

```mermaid
erDiagram
  company ||--o{ field : закреплена_за
  field ||--o{ calc_object : содержит
  formation ||--o{ calc_object : включает
  calc_object ||--o{ reserve_line : имеет
  resource_type ||--o{ reserve_line : характеризует
  reserve_category ||--o{ reserve_line : классифицирует
  calc_object ||--o| calc_params_oil : имеет
  calc_object ||--o| calc_params_gas : имеет
  calc_object ||--o| calc_params_condensate : имеет
  company {
    identifier company_id PK
    string name
  }
  field {
    identifier field_id PK
    identifier company_id FK
    string name
  }
  formation {
    identifier formation_id PK
    string name
  }
  calc_object {
    identifier calc_object_id PK
    identifier field_id FK
    identifier formation_id FK
    string name
  }
  resource_type {
    identifier resource_type_id PK
    string code UK
    string name
    string unit
  }
  reserve_category {
    identifier category_id PK
    string code UK
    string name
  }
  reserve_line {
    identifier reserve_line_id PK
    identifier calc_object_id FK
    identifier resource_type_id FK
    identifier category_id FK
    date as_of_date
    decimal geological
    decimal recoverable
  }
  calc_params_oil {
    identifier calc_object_id PK, FK
    decimal oil_area
    decimal net_oil_thickness
    decimal porosity
    decimal oil_saturation
    decimal conversion_factor
    decimal oil_density
    decimal oil_recovery_factor
  }
  calc_params_gas {
    identifier calc_object_id PK, FK
    decimal gas_area
    decimal net_gas_thickness
    decimal porosity
    decimal gas_saturation
    decimal initial_pressure
    decimal temperature_correction
    decimal gas_recovery_factor
  }
  calc_params_condensate {
    identifier calc_object_id PK, FK
    decimal potential_content
    decimal condensate_recovery_factor
  }
```

Логическая модель раскрывает атрибуты и ключи без типов конкретной СУБД; `PK`, `FK` и `UK` обозначают первичный, внешний и уникальный ключи. Для `reserve_line` сочетание (`calc_object_id`, `resource_type_id`, `category_id`, `as_of_date`) уникально целиком; отдельные его поля не являются уникальными. Значения `geological` и `recoverable` неотрицательны, причём `recoverable <= geological`; все компоненты указанного сочетания и оба значения обязательны.

## Физическая модель данных (ФМД)

```mermaid
erDiagram
  company ||--o{ field : закреплена_за
  field ||--o{ calc_object : содержит
  formation ||--o{ calc_object : включает
  calc_object ||--o{ reserve_line : имеет
  resource_type ||--o{ reserve_line : характеризует
  reserve_category ||--o{ reserve_line : классифицирует
  calc_object ||--o| calc_params_oil : имеет
  calc_object ||--o| calc_params_gas : имеет
  calc_object ||--o| calc_params_condensate : имеет
  company {
    integer company_id PK
    text name
  }
  field {
    integer field_id PK
    integer company_id FK
    text name
  }
  formation {
    integer formation_id PK
    text name
  }
  calc_object {
    bigint calc_object_id PK
    integer field_id FK
    integer formation_id FK
    text name
  }
  resource_type {
    smallint resource_type_id PK
    varchar(20) code UK
    text name
    varchar(20) unit
  }
  reserve_category {
    smallint category_id PK
    varchar(10) code UK
    text name
  }
  reserve_line {
    bigint reserve_line_id PK
    bigint calc_object_id FK
    smallint resource_type_id FK
    smallint category_id FK
    date as_of_date
    numeric(20,3) geological
    numeric(20,3) recoverable
  }
  calc_params_oil {
    bigint calc_object_id PK, FK
    numeric(16,3) oil_area
    numeric(12,3) net_oil_thickness
    numeric(7,6) porosity
    numeric(7,6) oil_saturation
    numeric(12,6) conversion_factor
    numeric(10,3) oil_density
    numeric(7,6) oil_recovery_factor
  }
  calc_params_gas {
    bigint calc_object_id PK, FK
    numeric(16,3) gas_area
    numeric(12,3) net_gas_thickness
    numeric(7,6) porosity
    numeric(7,6) gas_saturation
    numeric(12,3) initial_pressure
    numeric(12,6) temperature_correction
    numeric(7,6) gas_recovery_factor
  }
  calc_params_condensate {
    bigint calc_object_id PK, FK
    numeric(12,3) potential_content
    numeric(7,6) condensate_recovery_factor
  }
```

Физическая модель задаёт типы PostgreSQL; выбранная точность является проектным допущением и должна проверяться по исходным данным. Суррогатные ключи `company`, `field`, `formation`, `calc_object`, `resource_type`, `reserve_category` и `reserve_line` формируются средствами `GENERATED AS IDENTITY`; в таблицах параметров `calc_object_id` одновременно является первичным и внешним ключом и отдельно не генерируется. Внешние ключи, наименования, коды и единица измерения обязательны; отдельная запись параметров необязательна, но все её поля обязательны.

Допущение: площади задаются в га, толщины — в м, плотность нефти — в кг/м³, начальное давление — в МПа, потенциальное содержание конденсата — в г/м³. Пористость, насыщенности и коэффициенты извлечения задаются долями от 0 до 1; пересчётный коэффициент и температурная поправка положительны. Площади, толщины, плотность и давление положительны, содержание конденсата неотрицательно. Значения запасов выражены в единице соответствующего вида сырья: тыс. т для нефти и конденсата и млн м³ для газа.

Запись параметров не привязана к дате отдельным ключом и не позволяет восстановить параметры прежних подсчётов. Допущение: запись параметров может существовать независимо от наличия строки соответствующего вида сырья; проверка такой согласованности не входит в модель.

## Различия между уровнями

| Уровень | Что добавляется |
|---|---|
| КМД | Сущности, связи и их кардинальности. |
| ЛМД | Атрибуты, ключи, уникальность и правила целостности без типов PostgreSQL. |
| ФМД | Типы PostgreSQL, точность чисел, единицы измерения и способ формирования идентификаторов. |

## Принятые допущения

- Допущение: категории ограничены A, B1, B2, C1 и C2; согласно [классификации](https://sfo.rosnedra.gov.ru/data/Files/File/5209.htm), C1 и C2 являются категориями запасов.
- Допущение: компания и состав подсчётного объекта не версионируются; газ свободный и растворённый не разделяется.
- Допущение: значения параметров соответствуют последнему утверждённому подсчёту; набор параметров необязателен и не требует наличия строки соответствующего сырья.
- Допущение: площади выражены в га, толщины в м, плотность в кг/м³, давление в МПа, содержание конденсата в г/м³; коэффициенты и насыщенности задаются долями.
- Допущение: выбранные точность и диапазоны значений достаточны для учебных данных; сопоставимость оценок и отсутствие двойного учёта обеспечиваются при подготовке данных.
