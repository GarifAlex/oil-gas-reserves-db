# База данных запасов месторождений

Актуальная модель хранит первоначальные геологические и извлекаемые запасы нефти, газа и газового конденсата. В схеме `reserves` восемь таблиц. Одна строка `reserve_line` соответствует подсчётному объекту, виду сырья, категории и дате состояния. История состава объекта хранится отдельно.

1. [Предметная область и пять бизнес-вопросов](docs/01_domain.md)
2. [Сущности, связи и границы модели](docs/02_entities.md)
3. [Концептуальная, логическая и физическая модели](docs/03_models.md)
4. [Нормализация до 3НФ](docs/04_normalization.md)
5. [Схема PostgreSQL, ограничения и проверка](ddl/README.md)

## Запуск актуальной модели

В macOS с Postgres.app, если терминал не находит `psql`, добавьте каталог утилит в путь текущего сеанса.

```bash
export PATH="/Applications/Postgres.app/Contents/Versions/latest/bin:$PATH"
```

Для новой локальной базы PostgreSQL выполните команды из корня репозитория. Если база `oil_gas_reserves` уже создана, пропустите первую команду.

```bash
createdb oil_gas_reserves
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/01_reference.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/01_schema.sql
```

Для запуска в Docker используйте `docker compose up -d --wait`. При первом запуске с пустым томом `reserves_db` контейнер создаст схему и заполнит справочники. Проверка в контейнере выполняется отдельной командой.

```bash
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/01_schema.sql
```

В DBeaver откройте **oil_gas_reserves → Схемы → reserves → Таблицы**. Для локального сервера используется порт 5432, для Docker по умолчанию 5433. После установки в справочниках три вида сырья и пять категорий. Наполнение оценок относится к пункту 6.

<details>
<summary>Архив прежней модели coursework. Описанные ниже команды и результаты не относятся к схеме reserves.</summary>

Курсовой проект на PostgreSQL для учёта **утверждённых оценок запасов нефти, газа и газового конденсата**. Специалист может узнать остатки на отчётную дату, сравнить версии оценки и найти протокол утверждения.

[Полный текст курсовой работы](docs/coursework_report.md) · [Презентация к защите](docs/coursework_defense.pptx) · [Модель и границы проекта](docs/coursework.md) · [КМД, ЛМД и ФМД](diagrams/data_model.md) · [Требования преподавателя](docs/checklist.md) · [Как запустить](#как-запустить-курсовую)

## Как устроена база

В рабочей схеме `coursework` **12 предметных таблиц**. Месторождения, залежи и пласты описывают геологию. Объём закреплён за подсчётным объектом, а его связь с геологией хранится с периодами действия.

Одна строка `reserve_snapshot` содержит количество по **версии выпуска, подсчётному объекту, виду сырья, категории и показателю**. Дата состояния запасов и дата утверждения хранятся отдельно. Для сводки выбирается последняя утверждённая версия на нужную дату. Для новых выпусков база проверяет, совпадает ли состав загруженных позиций с ожидаемым.

## На какие вопросы отвечает проект

1. Каковы остаточные извлекаемые запасы по месторождениям и видам сырья на отчётную дату?
2. Как эти запасы распределены внутри выбранного месторождения по подсчётным объектам и категориям?
3. Как изменились остаточные запасы по сравнению с предыдущей отчётной датой?
4. Какие позиции добавлены, исключены или изменены между двумя утверждёнными версиями на одну дату?
5. Каким документом утверждён выпуск и изменилась ли редакция ПТД по сравнению с предыдущей версией?

[Пять бизнес-запросов в SQL](queries/business_questions.sql) · [Разбор запросов и правки для защиты](docs/queries_explained.md)

## Данные и результат

В рабочей таблице **24 621 строка запасов**. В демонстрации используются названия [семи реальных месторождений и их пластов](docs/coursework.md#географические-названия-учебного-набора). Объёмы запасов, состав подсчётных объектов и документы синтетические.

На 31.12.2025 в последней утверждённой версии демонстрационного выпуска для Ромашкинского месторождения числится **11 300 т остаточных извлекаемых запасов нефти**. Это на **100 т, или 0,89%**, больше предыдущей отчётной даты. [Функция расчёта изменения](queries/reserve_change_percent.sql)

[Витрина по Кимбаллу](mart/README.md) содержит **4 148 фактов**. Один факт отражает остаток на отчётную дату по подсчётному объекту и виду сырья. Три измерения описывают дату, сырьё и историческую версию состава объекта по SCD-2.

## Результаты замеров индексов

Замеры сняты на **PostgreSQL 15.20** из образа `postgres:15.20` в [Docker Compose](compose.yaml). В каждом сравнении выполняется один и тот же SQL по одному набору до и после создания тестового индекса. Параметры планировщика не менялись. В таблице приведены `shared hit + read` верхнего узла исполнения, без буферов планирования. Время одного прогона зависит от кэша, системы и параллельной нагрузки.

| Запрос | Добавленный индекс | Узел чтения до → после | Buffers до → после | Execution Time до → после, мс |
|---|---|---|---:|---:|
| История месторождения | B-tree по `field_id` | Seq Scan → Bitmap Heap Scan | 207 → 14 | 0,533 → 0,041 |
| Положительные остатки нефти | Частичный составной B-tree | Seq Scan → Bitmap Heap Scan | 211 → 18 | 0,903 → 0,036 |
| Поиск по части названия | GIN с `pg_trgm` | Parallel Seq Scan → Bitmap Heap Scan | 3 409 → 1 411 | 46,895 → 4,972 |
| Запасы за 2016 год в упорядоченной истории | BRIN по `as_of_date` | Parallel Seq Scan → Parallel Bitmap Heap Scan | 11 506 → 1 061 | 16,500 → 7,240 |
| Диапазон версий на копии рабочей таблицы | BRIN по `version_id` | Index Scan (PK) → Index Scan (PK) | 73 → 73 | 0,771 → 0,648 |

Оба B-tree проверены на копии 24 621 строки с тем же первичным ключом. Третий тип закрывает **GIN с `pg_trgm`**. Два замера BRIN показывают, как объём, физический порядок и наличие другого индекса влияют на выбор плана.

<details>
<summary>Что показывают EXPLAIN, ANALYZE и BUFFERS</summary>

- `EXPLAIN` показывает оценку планировщика, включая способ чтения, предполагаемое число строк и стоимость.
- `EXPLAIN (ANALYZE, BUFFERS)` выполняет запрос и дополняет план фактическими строками, временем, числом запусков узлов и обращениями к буферам. `shared hit` — блок уже был в буферах PostgreSQL, `shared read` — блок пришлось загрузить туда. Чтение при этом может обслуживаться кэшем ОС. Показатели родительского узла учитывают его дочерние узлы, поэтому строки Buffers по всему плану складывать не нужно.
- Отдельная команда `ANALYZE таблица` обновляет статистику для планировщика. Она не исполняет бизнес-запрос и не показывает его фактическое время.
- Планировщик может выбрать последовательное чтение при маленькой таблице или большой доле совпадений. При частичном индексе условие запроса должно подразумевать его предикат. Если другой индекс оценивается дешевле, PostgreSQL может оставить его, как в примере с первичным ключом.

</details>

### Полные планы до и после

<details>
<summary>История месторождения — B-tree по field_id</summary>

До индекса PostgreSQL просканировала всю копию таблицы запасов. B-tree находит адреса 132 позиций выбранного месторождения, а Bitmap Heap Scan читает только нужные страницы таблицы.

**До**

```text
QUERY PLAN
Aggregate  (cost=516.52..516.53 rows=1 width=32) (actual time=0.525..0.525 rows=1 loops=1)
  Buffers: shared hit=207
  InitPlan 1 (returns $0)
    ->  Seq Scan on field  (cost=0.00..1.93 rows=1 width=8) (actual time=0.003..0.004 rows=1 loops=1)
          Filter: (code = 'GEN-016'::text)
          Rows Removed by Filter: 73
          Buffers: shared hit=1
  ->  Seq Scan on reserve_snapshot s  (cost=0.00..513.76 rows=333 width=7) (actual time=0.018..0.515 rows=132 loops=1)
        Filter: (field_id = $0)
        Rows Removed by Filter: 24489
        Buffers: shared hit=207
Planning:
  Buffers: shared hit=70 read=1
Planning Time: 0.103 ms
Execution Time: 0.533 ms
(15 rows)
```

**После**

```text
QUERY PLAN
Aggregate  (cost=227.84..227.85 rows=1 width=32) (actual time=0.033..0.033 rows=1 loops=1)
  Buffers: shared hit=12 read=2
  InitPlan 1 (returns $0)
    ->  Seq Scan on field  (cost=0.00..1.93 rows=1 width=8) (actual time=0.003..0.004 rows=1 loops=1)
          Filter: (code = 'GEN-016'::text)
          Rows Removed by Filter: 73
          Buffers: shared hit=1
  ->  Bitmap Heap Scan on reserve_snapshot s  (cost=6.87..225.08 rows=333 width=7) (actual time=0.015..0.023 rows=132 loops=1)
        Recheck Cond: (field_id = $0)
        Heap Blocks: exact=11
        Buffers: shared hit=12 read=2
        ->  Bitmap Index Scan on coursework_snapshot_field_idx  (cost=0.00..6.78 rows=333 width=0) (actual time=0.013..0.013 rows=132 loops=1)
              Index Cond: (field_id = $0)
              Buffers: shared hit=1 read=2
Planning:
  Buffers: shared hit=13 read=1
Planning Time: 0.067 ms
Execution Time: 0.041 ms
(18 rows)
```

</details>

<details>
<summary>Положительные остатки нефти — Частичный составной B-tree</summary>

Составной ключ покрывает три равенства, а условие `quantity > 0` ограничивает размер индекса. После фильтра в обоих планах остаётся 30 позиций. С индексом PostgreSQL читает только страницы, где содержатся их строки.

**До**

```text
QUERY PLAN
Aggregate  (cost=716.78..716.79 rows=1 width=32) (actual time=0.898..0.898 rows=1 loops=1)
  Buffers: shared hit=211
  InitPlan 1 (returns $0)
    ->  Seq Scan on field  (cost=0.00..1.93 rows=1 width=8) (actual time=0.001..0.003 rows=1 loops=1)
          Filter: (code = 'GEN-016'::text)
          Rows Removed by Filter: 73
          Buffers: shared hit=1
  InitPlan 2 (returns $1)
    ->  Index Scan using commodity_code_key on commodity  (cost=0.15..8.17 rows=1 width=2) (actual time=0.003..0.003 rows=1 loops=1)
          Index Cond: (code = 'OIL'::text)
          Buffers: shared hit=2
  InitPlan 3 (returns $2)
    ->  Index Scan using reserve_metric_code_key on reserve_metric  (cost=0.15..8.17 rows=1 width=2) (actual time=0.001..0.002 rows=1 loops=1)
          Index Cond: (code = 'REC_REMAINING'::text)
          Buffers: shared hit=2
  ->  Seq Scan on reserve_snapshot s  (cost=0.00..698.42 rows=37 width=7) (actual time=0.029..0.895 rows=30 loops=1)
        Filter: ((quantity > '0'::numeric) AND (field_id = $0) AND (commodity_id = $1) AND (metric_id = $2))
        Rows Removed by Filter: 24591
        Buffers: shared hit=211
Planning:
  Buffers: shared hit=90
Planning Time: 0.095 ms
Execution Time: 0.903 ms
(23 rows)
```

**После**

```text
QUERY PLAN
Aggregate  (cost=118.42..118.43 rows=1 width=32) (actual time=0.025..0.026 rows=1 loops=1)
  Buffers: shared hit=16 read=2
  InitPlan 1 (returns $0)
    ->  Seq Scan on field  (cost=0.00..1.93 rows=1 width=8) (actual time=0.002..0.004 rows=1 loops=1)
          Filter: (code = 'GEN-016'::text)
          Rows Removed by Filter: 73
          Buffers: shared hit=1
  InitPlan 2 (returns $1)
    ->  Index Scan using commodity_code_key on commodity  (cost=0.15..8.17 rows=1 width=2) (actual time=0.002..0.002 rows=1 loops=1)
          Index Cond: (code = 'OIL'::text)
          Buffers: shared hit=2
  InitPlan 3 (returns $2)
    ->  Index Scan using reserve_metric_code_key on reserve_metric  (cost=0.15..8.17 rows=1 width=2) (actual time=0.001..0.001 rows=1 loops=1)
          Index Cond: (code = 'REC_REMAINING'::text)
          Buffers: shared hit=2
  ->  Bitmap Heap Scan on reserve_snapshot s  (cost=4.76..100.06 rows=37 width=7) (actual time=0.016..0.021 rows=30 loops=1)
        Recheck Cond: ((field_id = $0) AND (commodity_id = $1) AND (metric_id = $2) AND (quantity > '0'::numeric))
        Heap Blocks: exact=11
        Buffers: shared hit=16 read=2
        ->  Bitmap Index Scan on coursework_snapshot_positive_detail_idx  (cost=0.00..4.75 rows=37 width=0) (actual time=0.014..0.014 rows=30 loops=1)
              Index Cond: ((field_id = $0) AND (commodity_id = $1) AND (metric_id = $2))
              Buffers: shared hit=5 read=2
Planning:
  Buffers: shared hit=22 read=1
Planning Time: 0.131 ms
Execution Time: 0.036 ms
(26 rows)
```

</details>

<details>
<summary>Поиск по части названия — GIN с pg_trgm</summary>

Шаблон `ILIKE '%Южный участок 017%'` нашёл 625 совпадений среди 240 000 синтетических названий. GIN нашёл кандидатов по триграммам. Bitmap Heap Scan перепроверил исходное условие и исключил 54 ложных совпадения.

**До**

```text
QUERY PLAN
Finalize Aggregate  (cost=5659.24..5659.25 rows=1 width=8) (actual time=45.963..46.883 rows=1 loops=1)
  Buffers: shared hit=2080 read=1329
  ->  Gather  (cost=5659.02..5659.23 rows=2 width=8) (actual time=45.920..46.880 rows=3 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=2080 read=1329
        ->  Partial Aggregate  (cost=4659.02..4659.03 rows=1 width=8) (actual time=44.861..44.861 rows=1 loops=3)
              Buffers: shared hit=2080 read=1329
              ->  Parallel Seq Scan on object_catalog  (cost=0.00..4659.00 rows=10 width=0) (actual time=0.188..44.847 rows=208 loops=3)
                    Filter: (name ~~* '%Южный участок 017%'::text)
                    Rows Removed by Filter: 79792
                    Buffers: shared hit=2080 read=1329
Planning:
  Buffers: shared hit=11
Planning Time: 0.142 ms
Execution Time: 46.895 ms
(16 rows)
```

**После**

```text
QUERY PLAN
Aggregate  (cost=3519.17..3519.18 rows=1 width=8) (actual time=4.961..4.962 rows=1 loops=1)
  Buffers: shared hit=1411
  ->  Bitmap Heap Scan on object_catalog  (cost=214.79..3513.11 rows=2424 width=0) (actual time=4.370..4.943 rows=625 loops=1)
        Recheck Cond: (name ~~* '%Южный участок 017%'::text)
        Rows Removed by Index Recheck: 54
        Heap Blocks: exact=644
        Buffers: shared hit=1411
        ->  Bitmap Index Scan on object_catalog_name_gin  (cost=0.00..214.18 rows=2424 width=0) (actual time=4.328..4.328 rows=679 loops=1)
              Index Cond: (name ~~* '%Южный участок 017%'::text)
              Buffers: shared hit=767
Planning:
  Buffers: shared hit=12
Planning Time: 0.136 ms
Execution Time: 4.972 ms
(14 rows)
```

</details>

<details>
<summary>Запасы за 2016 год в упорядоченной истории — BRIN по as_of_date</summary>

Отобрано 111 750 из 1 231 050 строк. При корреляции даты с физическим порядком `1` BRIN отсёк большинство диапазонов страниц, а Bitmap Heap Scan перепроверил строки на оставшихся страницах. B-tree по дате у этой таблицы отсутствует.

**До**

```text
QUERY PLAN
Finalize Aggregate  (cost=20317.58..20317.59 rows=1 width=32) (actual time=15.674..16.489 rows=1 loops=1)
  Buffers: shared hit=2080 read=9426
  ->  Gather  (cost=20317.36..20317.57 rows=2 width=32) (actual time=15.644..16.485 rows=3 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=2080 read=9426
        ->  Partial Aggregate  (cost=19317.36..19317.37 rows=1 width=32) (actual time=14.605..14.606 rows=1 loops=3)
              Buffers: shared hit=2080 read=9426
              ->  Parallel Seq Scan on reserve_history  (cost=0.00..19200.06 rows=46917 width=7) (actual time=2.186..12.870 rows=37250 loops=3)
                    Filter: ((as_of_date >= '2016-01-01'::date) AND (as_of_date < '2017-01-01'::date))
                    Rows Removed by Filter: 373100
                    Buffers: shared hit=2080 read=9426
Planning:
  Buffers: shared hit=17
Planning Time: 0.058 ms
Execution Time: 16.500 ms
(16 rows)
```

**После**

```text
QUERY PLAN
Finalize Aggregate  (cost=13366.41..13366.42 rows=1 width=32) (actual time=6.425..7.228 rows=1 loops=1)
  Buffers: shared hit=5 read=1056
  ->  Gather  (cost=13366.19..13366.40 rows=2 width=32) (actual time=6.395..7.224 rows=3 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=5 read=1056
        ->  Partial Aggregate  (cost=12366.19..12366.20 rows=1 width=32) (actual time=5.415..5.415 rows=1 loops=3)
              Buffers: shared hit=5 read=1056
              ->  Parallel Bitmap Heap Scan on reserve_history  (cost=39.87..12251.16 rows=46010 width=7) (actual time=0.084..3.548 rows=37250 loops=3)
                    Recheck Cond: ((as_of_date >= '2016-01-01'::date) AND (as_of_date < '2017-01-01'::date))
                    Rows Removed by Index Recheck: 414
                    Heap Blocks: lossy=418
                    Buffers: shared hit=5 read=1056
                    ->  Bitmap Index Scan on reserve_history_date_brin  (cost=0.00..12.26 rows=112846 width=0) (actual time=0.147..0.147 rows=10560 loops=1)
                          Index Cond: ((as_of_date >= '2016-01-01'::date) AND (as_of_date < '2017-01-01'::date))
                          Buffers: shared hit=5
Planning:
  Buffers: shared hit=14
Planning Time: 0.070 ms
Execution Time: 7.240 ms
(20 rows)
```

</details>

<details>
<summary>Диапазон версий на копии рабочей таблицы — BRIN по version_id</summary>

На копии из 24 621 строки корреляция `version_id` равна `1`. Во всех прогонах PostgreSQL оставила B-tree первичного ключа, у которого `version_id` стоит первым. В первом прогоне было 243 → 73 буферных обращения, а в повторных — 73 → 73. Дополнительные обращения первого прогона видны в подзапросах к `assessment_version`. BRIN отсутствует во всех фактических планах этого запроса, поэтому разница времени или буферов не свидетельствует о выигрыше от этого индекса.

**До**

```text
QUERY PLAN
HashAggregate  (cost=193.18..193.29 rows=9 width=36) (actual time=0.759..0.761 rows=9 loops=1)
  Group Key: s.commodity_id, s.metric_id
  Batches: 1  Memory Usage: 24kB
  Buffers: shared hit=43 read=30
  InitPlan 1 (returns $0)
    ->  Bitmap Heap Scan on assessment_version  (cost=4.15..8.16 rows=1 width=8) (actual time=0.013..0.013 rows=1 loops=1)
          Recheck Cond: ((as_of_date = '2015-12-31'::date) AND (version_no = 1))
          Heap Blocks: exact=1
          Buffers: shared hit=2
          ->  Bitmap Index Scan on assessment_version_as_of_date_version_no_key  (cost=0.00..4.14 rows=1 width=0) (actual time=0.001..0.001 rows=1 loops=1)
                Index Cond: ((as_of_date = '2015-12-31'::date) AND (version_no = 1))
                Buffers: shared hit=1
  InitPlan 2 (returns $1)
    ->  Bitmap Heap Scan on assessment_version assessment_version_1  (cost=4.15..8.16 rows=1 width=8) (actual time=0.001..0.001 rows=1 loops=1)
          Recheck Cond: ((as_of_date = '2016-12-31'::date) AND (version_no = 1))
          Heap Blocks: exact=1
          Buffers: shared hit=2
          ->  Bitmap Index Scan on assessment_version_as_of_date_version_no_key  (cost=0.00..4.14 rows=1 width=0) (actual time=0.000..0.000 rows=1 loops=1)
                Index Cond: ((as_of_date = '2016-12-31'::date) AND (version_no = 1))
                Buffers: shared hit=1
  ->  Index Scan using reserve_snapshot_pkey on reserve_snapshot s  (cost=0.41..175.93 rows=123 width=11) (actual time=0.024..0.360 rows=4470 loops=1)
        Index Cond: ((version_id >= $0) AND (version_id <= $1))
        Buffers: shared hit=43 read=30
Planning:
  Buffers: shared hit=74
Planning Time: 0.085 ms
Execution Time: 0.771 ms
(27 rows)
```

**После**

```text
QUERY PLAN
HashAggregate  (cost=193.18..193.29 rows=9 width=36) (actual time=0.637..0.638 rows=9 loops=1)
  Group Key: s.commodity_id, s.metric_id
  Batches: 1  Memory Usage: 24kB
  Buffers: shared hit=73
  InitPlan 1 (returns $0)
    ->  Bitmap Heap Scan on assessment_version  (cost=4.15..8.16 rows=1 width=8) (actual time=0.002..0.002 rows=1 loops=1)
          Recheck Cond: ((as_of_date = '2015-12-31'::date) AND (version_no = 1))
          Heap Blocks: exact=1
          Buffers: shared hit=2
          ->  Bitmap Index Scan on assessment_version_as_of_date_version_no_key  (cost=0.00..4.14 rows=1 width=0) (actual time=0.001..0.001 rows=1 loops=1)
                Index Cond: ((as_of_date = '2015-12-31'::date) AND (version_no = 1))
                Buffers: shared hit=1
  InitPlan 2 (returns $1)
    ->  Bitmap Heap Scan on assessment_version assessment_version_1  (cost=4.15..8.16 rows=1 width=8) (actual time=0.001..0.001 rows=1 loops=1)
          Recheck Cond: ((as_of_date = '2016-12-31'::date) AND (version_no = 1))
          Heap Blocks: exact=1
          Buffers: shared hit=2
          ->  Bitmap Index Scan on assessment_version_as_of_date_version_no_key  (cost=0.00..4.14 rows=1 width=0) (actual time=0.000..0.000 rows=1 loops=1)
                Index Cond: ((as_of_date = '2016-12-31'::date) AND (version_no = 1))
                Buffers: shared hit=1
  ->  Index Scan using reserve_snapshot_pkey on reserve_snapshot s  (cost=0.41..175.93 rows=123 width=11) (actual time=0.005..0.236 rows=4470 loops=1)
        Index Cond: ((version_id >= $0) AND (version_id <= $1))
        Buffers: shared hit=73
Planning:
  Buffers: shared hit=31
Planning Time: 0.063 ms
Execution Time: 0.648 ms
(27 rows)
```

</details>

<details>
<summary>Как повторить замеры</summary>

Выполните из корня проекта после запуска Compose. Ключ `-A` сохраняет полный план без табличного выравнивания.

```bash
docker compose up -d --wait
docker compose exec -T db psql -X -A -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < queries/benchmark_indexes.sql
```

[Сценарий замеров](queries/benchmark_indexes.sql) создаёт таблицы и индексы в `demo_idx`. Для каждого замера он обновляет статистику, получает исходный план, добавляет индекс, обновляет статистику и выполняет тот же запрос. В конце транзакция откатывается. Рабочие индексы установлены из [ddl/analytics_indexes.sql](ddl/analytics_indexes.sql) и при сравнении остаются на месте.

</details>

## Где искать файлы

| Папка | Содержимое |
|---|---|
| [ddl/](ddl/) | Схема PostgreSQL, словарь полей, ограничения и индексы |
| [data/](data/) | Исходные учебные данные и генератор большого набора |
| [queries/](queries/) | Запросы, функция и проверки |
| [mart/](mart/) | Скрипт построения витрины |
| [diagrams/](diagrams/) | Концептуальная, логическая и физическая модели |
| [docs/](docs/) | [Курсовая работа](docs/coursework_report.md), модель, нормализация и чек-лист |

## Как запустить курсовую

<details>
<summary>Через Docker Compose</summary>

Запустите Docker, затем выполните эту команду из корня репозитория.

```bash
docker compose up -d --wait
```

[compose.yaml](compose.yaml) запускает PostgreSQL 15.20. При первом старте на пустом томе он устанавливает `coursework`, загружает малый и большой наборы, создаёт функцию, индексы и витрину.

| Параметр DBeaver | Значение по умолчанию |
|---|---|
| Хост | `127.0.0.1` |
| Порт | `5433` |
| База | `oil_gas_reserves` |
| Пользователь | `coursework` |
| Пароль | `coursework` |

Порт и учебный пароль можно задать перед первым запуском через `COURSEWORK_DB_PORT` и `COURSEWORK_DB_PASSWORD`. Три команды ниже запускают отчёты и проверки из терминала.

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < queries/business_questions.sql
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < queries/validate_schema.sql
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < queries/validate_project.sql
```

Команда `docker compose down` остановит и удалит контейнер. Учебная база сохраняется в именованном томе, поэтому при повторном пуске SQL-скрипты инициализации заново не выполняются.

</details>

<details>
<summary>Демонстрация нормализации до 3НФ</summary>

После запуска Compose выполните из корня проекта.

```bash
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < ddl/normalization_demo.sql
```

Сценарий создаёт таблицы в `demo_norm` и читает исходные строки по Ромашкинскому месторождению из `coursework`. Пробные вставки, изменения и удаления откатываются. [Таблицы, зависимости и результаты по стадиям](docs/normalization.md)

</details>

<details>
<summary>Через локальную PostgreSQL или DBeaver</summary>

Для чистой базы PostgreSQL 14+ выполните команды по порядку. Для установки `btree_gist` нужны соответствующие права в базе.

```bash
createdb oil_gas_reserves
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/schema.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/data_dictionary.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/approval_date.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/demo_seed.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/release_integrity.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/large_dataset.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/demo_geography.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/reserve_change_percent.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/analytics_indexes.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f mart/reserve_mart.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/business_questions.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/validate_schema.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/validate_project.sql
```

В DBeaver на чистой базе выполните скрипты в том же порядке через **Execute SQL Script**. DDL таблиц, словарь, проверки даты и полноты и малое наполнение применяются по одному разу. Генератор, функция, индексы, пересборка витрины и отчёты допускают повторный запуск.

</details>

</details>
