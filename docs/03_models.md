# 3. Концептуальная, логическая и физическая модели

## Концептуальная модель данных (КМД)

```mermaid
erDiagram
  "Месторождение"
  "Пласт"
  "Залежь"
  "Залежь в пласте"
  "Подсчётный объект"
  "Состав подсчётного объекта"
  "Вид сырья"
  "Категория запасов"
  "Строка запасов"
  "Параметры подсчёта нефти"
  "Параметры подсчёта газа"
  "Параметры подсчёта конденсата"
```

Диаграмма показывает двенадцать сущностей предметной области без атрибутов и связей согласно замечанию. Соответствие русских названий и идентификаторов физической модели приведено в таблице сущностей раздела 2.

## Логическая модель данных (ЛМД)

```mermaid
erDiagram
  "Месторождение" ||--o{ "Подсчётный объект" : содержит
  "Месторождение" ||--o{ "Залежь" : содержит
  "Залежь" ||--o{ "Залежь в пласте" : связана
  "Пласт" ||--o{ "Залежь в пласте" : включает
  "Подсчётный объект" ||--o{ "Состав подсчётного объекта" : имеет
  "Залежь в пласте" ||--o{ "Состав подсчётного объекта" : входит
  "Подсчётный объект" ||--o{ "Строка запасов" : имеет
  "Вид сырья" ||--o{ "Строка запасов" : характеризует
  "Категория запасов" ||--o{ "Строка запасов" : классифицирует
  "Подсчётный объект" ||--o| "Параметры подсчёта нефти" : имеет
  "Подсчётный объект" ||--o| "Параметры подсчёта газа" : имеет
  "Подсчётный объект" ||--o| "Параметры подсчёта конденсата" : имеет
  "Месторождение" {
    identifier field_id PK
    string name
  }
  "Пласт" {
    identifier formation_id PK
    string name
  }
  "Залежь" {
    identifier reservoir_id PK
    identifier field_id FK
    string name
  }
  "Залежь в пласте" {
    identifier reservoir_id PK, FK
    identifier formation_id PK, FK
  }
  "Подсчётный объект" {
    identifier calc_object_id PK
    identifier field_id FK
    string name
  }
  "Состав подсчётного объекта" {
    identifier calc_object_id PK, FK
    identifier reservoir_id PK, FK
    identifier formation_id PK, FK
    identifier field_id FK
  }
  "Вид сырья" {
    identifier resource_type_id PK
    string code UK
    string name
    string unit
  }
  "Категория запасов" {
    identifier category_id PK
    string code UK
    string name
  }
  "Строка запасов" {
    identifier reserve_line_id PK
    identifier calc_object_id FK
    identifier resource_type_id FK
    identifier category_id FK
    date as_of_date
    decimal geological
    decimal recoverable
  }
  "Параметры подсчёта нефти" {
    identifier calc_object_id PK, FK
    decimal oil_area
    decimal net_oil_thickness
    decimal porosity
    decimal oil_saturation
    decimal conversion_factor
    decimal oil_density
    decimal oil_recovery_factor
  }
  "Параметры подсчёта газа" {
    identifier calc_object_id PK, FK
    decimal gas_area
    decimal net_gas_thickness
    decimal porosity
    decimal gas_saturation
    decimal initial_pressure
    decimal temperature_correction
    decimal gas_recovery_factor
  }
  "Параметры подсчёта конденсата" {
    identifier calc_object_id PK, FK
    decimal potential_content
    decimal condensate_recovery_factor
  }
```

Логическая модель показывает сущности с русскими названиями, их атрибуты, ключи и связи без типов конкретной СУБД; `||` означает ровно одну запись, `o{` — от нуля до многих, `o|` — ноль или одну запись; `PK`, `FK` и `UK` обозначают первичный, внешний и уникальный ключи. Для `reserve_line` сочетание (`calc_object_id`, `resource_type_id`, `category_id`, `as_of_date`) уникально целиком; отдельные его поля не являются уникальными. Значения `geological` и `recoverable` неотрицательны, причём `recoverable <= geological`; все компоненты указанного сочетания и оба значения обязательны. Связь `reservoir_formation` имеет составной ключ (`reservoir_id`, `formation_id`); в `calc_object_reservoir` ключ составляют (`calc_object_id`, `reservoir_id`, `formation_id`). Запись состава ссылается на существующую пару залежь — пласт и на объект; составные внешние ключи (`calc_object_id`, `field_id`) и (`reservoir_id`, `field_id`) обеспечивают принадлежность объекта и залежи одному месторождению.

## Физическая модель данных (ФМД)

```mermaid
erDiagram
  field ||--o{ calc_object : содержит
  field ||--o{ reservoir : содержит
  reservoir ||--o{ reservoir_formation : связана
  formation ||--o{ reservoir_formation : включает
  calc_object ||--o{ calc_object_reservoir : имеет
  reservoir_formation ||--o{ calc_object_reservoir : входит
  calc_object ||--o{ reserve_line : имеет
  resource_type ||--o{ reserve_line : характеризует
  reserve_category ||--o{ reserve_line : классифицирует
  calc_object ||--o| calc_params_oil : имеет
  calc_object ||--o| calc_params_gas : имеет
  calc_object ||--o| calc_params_condensate : имеет
  field {
    integer field_id PK
    text name
  }
  formation {
    integer formation_id PK
    text name
  }
  reservoir {
    bigint reservoir_id PK
    integer field_id FK
    text name
  }
  reservoir_formation {
    bigint reservoir_id PK, FK
    integer formation_id PK, FK
  }
  calc_object {
    bigint calc_object_id PK
    integer field_id FK
    text name
  }
  calc_object_reservoir {
    bigint calc_object_id PK, FK
    bigint reservoir_id PK, FK
    integer formation_id PK, FK
    integer field_id FK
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

Физическая модель задаёт типы PostgreSQL; выбранная точность является проектным допущением и должна проверяться по исходным данным. Суррогатные ключи `field`, `formation`, `reservoir`, `calc_object`, `resource_type`, `reserve_category` и `reserve_line` формируются средствами `GENERATED AS IDENTITY`; в таблицах параметров `calc_object_id` одновременно является первичным и внешним ключом и отдельно не генерируется. Для составных ссылок пары (`calc_object_id`, `field_id`) в `calc_object` и (`reservoir_id`, `field_id`) в `reservoir` объявляются уникальными. Все поля таблиц связей обязательны; наличие хотя бы одной строки состава для используемого объекта требует дополнительной проверки на этапе загрузки. Внешние ключи, наименования, коды и единица измерения обязательны; отдельная запись параметров необязательна, но все её поля обязательны.

Допущение: площади задаются в га, толщины — в м, плотность нефти — в кг/м³, начальное давление — в МПа, потенциальное содержание конденсата — в г/м³. Пористость, насыщенности и коэффициенты извлечения задаются долями от 0 до 1; пересчётный коэффициент и температурная поправка положительны. Площади, толщины, плотность и давление положительны, содержание конденсата неотрицательно. Значения запасов выражены в единице соответствующего вида сырья: тыс. т для нефти и конденсата и млн м³ для газа.

Запись параметров не привязана к дате отдельным ключом и не позволяет восстановить параметры прежних подсчётов. Допущение: запись параметров может существовать независимо от наличия строки соответствующего вида сырья; проверка такой согласованности не входит в модель.

## Различия между уровнями

| Уровень | Что добавляется |
|---|---|
| КМД | Сущности предметной области без атрибутов и связей по замечанию. |
| ЛМД | Связи и кардинальности, атрибуты, ключи и правила целостности без типов PostgreSQL. |
| ФМД | Типы PostgreSQL, точность чисел, единицы измерения и способ формирования идентификаторов. |

## Принятые допущения

- Допущение: категории ограничены A, B1, B2, C1 и C2; согласно [классификации](https://sfo.rosnedra.gov.ru/data/Files/File/5209.htm), C1 и C2 являются категориями запасов.
- Допущение: объект и входящие залежи относятся к одному месторождению; состав подсчётного объекта не версионируется; газ свободный и растворённый не разделяется.
- Допущение: для используемого объекта состав указан; запасы относятся к объекту целиком и не распределяются между залежами и пластами.
- Допущение: значения параметров соответствуют последнему утверждённому подсчёту; набор параметров необязателен и не требует наличия строки соответствующего сырья.
- Допущение: площади выражены в га, толщины в м, плотность в кг/м³, давление в МПа, содержание конденсата в г/м³; коэффициенты и насыщенности задаются долями.
- Допущение: выбранные точность и диапазоны значений достаточны для учебных данных; сопоставимость оценок и отсутствие двойного учёта обеспечиваются при подготовке данных.
