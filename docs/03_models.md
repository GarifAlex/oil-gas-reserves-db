# 3. Концептуальная, логическая и физическая модели

## Концептуальная модель данных (КМД)

```mermaid
erDiagram
  "Месторождение"
  "Пласт"
  "Залежь"
  "Подсчётный объект"
  "Состав подсчётного объекта"
  "Вид сырья"
  "Категория запасов"
  "Оценка запасов"
```

Диаграмма показывает восемь сущностей предметной области без атрибутов и связей согласно замечанию. Соответствие русских названий и идентификаторов физической модели приведено в таблице сущностей раздела 2.

## Логическая модель данных (ЛМД)

```mermaid
erDiagram
  "Месторождение" ||--o{ "Подсчётный объект" : содержит
  "Месторождение" ||--o{ "Залежь" : содержит
  "Подсчётный объект" ||--o{ "Состав подсчётного объекта" : имеет
  "Залежь" ||--o{ "Состав подсчётного объекта" : входит
  "Пласт" ||--o{ "Состав подсчётного объекта" : входит
  "Подсчётный объект" ||--o{ "Оценка запасов" : имеет
  "Вид сырья" ||--o{ "Оценка запасов" : характеризует
  "Категория запасов" ||--o{ "Оценка запасов" : классифицирует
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
  "Оценка запасов" {
    identifier reserve_line_id PK
    identifier calc_object_id FK
    identifier resource_type_id FK
    identifier category_id FK
    date as_of_date
    decimal geological
    decimal recoverable
  }
```

Логическая модель показывает сущности с русскими названиями, их атрибуты, ключи и связи без типов конкретной СУБД; `||` означает ровно одну запись, `o{` — от нуля до многих, `o|` — ноль или одну запись; `PK`, `FK` и `UK` обозначают первичный, внешний и уникальный ключи. Для `reserve_line` сочетание (`calc_object_id`, `resource_type_id`, `category_id`, `as_of_date`) уникально целиком; отдельные его поля не являются уникальными. Значения `geological` и `recoverable` неотрицательны, причём `recoverable <= geological`; все компоненты указанного сочетания и оба значения обязательны. В `calc_object_reservoir` ключ составляют (`calc_object_id`, `reservoir_id`, `formation_id`); запись состава ссылается на объект, залежь и пласт. Пара «залежь — пласт» фиксируется только в составе объекта; её геологическая корректность обеспечивается исходными данными, поскольку отдельной таблицы таких пар нет. При этом составные внешние ключи (`calc_object_id`, `field_id`) и (`reservoir_id`, `field_id`) обеспечивают принадлежность объекта и залежи одному месторождению.

## Физическая модель данных (ФМД)

```mermaid
erDiagram
  field ||--o{ calc_object : содержит
  field ||--o{ reservoir : содержит
  calc_object ||--o{ calc_object_reservoir : имеет
  reservoir ||--o{ calc_object_reservoir : входит
  formation ||--o{ calc_object_reservoir : входит
  calc_object ||--o{ reserve_line : имеет
  resource_type ||--o{ reserve_line : характеризует
  reserve_category ||--o{ reserve_line : классифицирует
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
```

Физическая модель задаёт типы PostgreSQL; выбранная точность является проектным допущением и должна проверяться по исходным данным. Суррогатные ключи `field`, `formation`, `reservoir`, `calc_object`, `resource_type`, `reserve_category` и `reserve_line` формируются средствами `GENERATED AS IDENTITY`. Для составных ссылок пары (`calc_object_id`, `field_id`) в `calc_object` и (`reservoir_id`, `field_id`) в `reservoir` объявляются уникальными. Все поля таблиц связей обязательны; наличие хотя бы одной строки состава для используемого объекта требует дополнительной проверки на этапе загрузки. Внешние ключи, наименования, коды и единица измерения обязательны.

Значения запасов выражены в единице соответствующего вида сырья: тыс. т для нефти и конденсата и млн м³ для газа. Исходные параметры и формулы подсчёта в модели не хранятся.

## Различия между уровнями

| Уровень | Что добавляется |
|---|---|
| КМД | Сущности предметной области без атрибутов и связей по замечанию. |
| ЛМД | Связи и кардинальности, атрибуты, ключи и правила целостности без типов PostgreSQL. |
| ФМД | Типы PostgreSQL, точность чисел, единицы измерения и способ формирования идентификаторов. |

## Принятые допущения

- Допущение: категории ограничены A, B1, B2, C1 и C2; согласно [классификации](https://sfo.rosnedra.gov.ru/data/Files/File/5209.htm), C1 и C2 являются категориями запасов.
- Допущение: объект и входящие залежи относятся к одному месторождению; состав подсчётного объекта не версионируется; газ свободный и растворённый не разделяется.
- Допущение: связь залежи с пластом фиксируется только в составе объекта; несколько отдельных частей одной пары «залежь — пласт» внутри объекта не различаются.
- Допущение: для используемого объекта состав указан; запасы относятся к объекту целиком и не распределяются между залежами и пластами.
- Допущение: выбранные точность и диапазоны значений достаточны для учебных данных; сопоставимость оценок и отсутствие двойного учёта обеспечиваются при подготовке данных.
