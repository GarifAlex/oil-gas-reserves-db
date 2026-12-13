# База данных запасов углеводородов по месторождениям

Курсовой проект на PostgreSQL. В схеме `reserves` хранятся оценки первоначальных геологических и извлекаемых запасов нефти, газа и газового конденсата. Для каждой оценки указана накопленная добыча. PostgreSQL вычисляет оба остатка. Выполнены все 11 пунктов [требований курсовой работы](docs/checklist.md).

[Запуск](#запуск-актуальной-модели) · [Схема базы](#как-устроен-учёт) · [Замеры индексов](#индексы-и-планы-выполнения) · [Пять запросов](queries/README.md#пункт-8-бизнес-вопросы) · [Витрина](mart/README.md)

## Материалы курсовой

| Пункт | Результат |
|---|---|
| 1 | [Описание предметной области и пять бизнес-вопросов](docs/01_domain.md) |
| 2 | [Восемь сущностей, связи и границы модели](docs/02_entities.md) |
| 3 | [Концептуальная, логическая и физическая модели](docs/03_models.md) |
| 4 | [Пример нормализации ведомости и проверка 3НФ](docs/04_normalization.md) · [Таблицы для DBeaver](ddl/02_normalization.sql) · [Три аномалии](tests/03_normalization.sql) |
| 5 | [DDL и ограничения целостности](ddl/README.md) · [Справочники](data/README.md) · [Тесты](tests/01_schema.sql) |
| 6 | [Генератор учебных данных](data/02_generate.sql) · [Распределение оценок](data/README.md) · [Проверка данных](tests/02_data.sql) |
| 7 | [Три индекса](queries/01_indexes.sql) · [Сравнение планов](#индексы-и-планы-выполнения) · [Полный вывод EXPLAIN ANALYZE](queries/explain_results.txt) |
| 8 | [Пять запросов и примеры результатов](queries/README.md#пункт-8-бизнес-вопросы) · [Проверка запросов](tests/04_queries.sql) |
| 9 | [Функция изменения оценки в процентах](queries/09_change_pct.sql) · [Тестовые вызовы](tests/06_change_pct.sql) |
| 10 | [Витрина по Кимбаллу и SCD-2](mart/README.md) · [Пример отчёта](mart/03_report.sql) · [Сверка с источником](tests/07_mart.sql) |
| 11 | [Репозиторий на GitHub](https://github.com/GarifAlex/oil-gas-reserves-db) · [Локальная установка](#локальный-postgresql) · [Docker Compose](#docker-compose) |

## Как устроен учёт

**Центральная сущность — подсчётный объект** (`calc_object`). Объект определяется месторождением и локальным номером. По этому ключу отдельно находят состав на дату и оценки запасов.

[Материалы для защиты, PDF](output/pdf/Курсовая%20—%20запасы%20углеводородов.pdf) · [ФМД крупным планом](output/pdf/ФМД%20—%20локальные%20номера.pdf)

Одна строка `reserve_line` содержит оценку для одного подсчётного объекта, вида сырья, категории и даты состояния. В таблице `calc_object_composition` отдельно хранится история вхождения пар «залежь — пласт» в состав объекта. Если в объект входят два пласта, его оценку включают в итог по месторождению один раз.

```mermaid
erDiagram
  direction LR
  field ||--|{ calc_object : содержит
  field ||--|{ reservoir : содержит
  field ||--|{ formation : включает
  calc_object ||--|{ calc_object_composition : имеет
  reservoir ||--o{ calc_object_composition : входит
  formation ||--o{ calc_object_composition : входит
  calc_object ||..|{ reserve_line : имеет
  resource_type ||..o{ reserve_line : характеризует
  reserve_category ||..o{ reserve_line : классифицирует
```

На логической схеме двойная черта означает ровно одну запись, черта с «лапкой» — одну или несколько, кружок с «лапкой» — от нуля до многих. Месторождение включает одну или несколько залежей. В готовом наборе у каждого месторождения также есть хотя бы один пласт и один подсчётный объект. У каждого объекта есть хотя бы одна запись состава и одна или несколько оценок. Обязательный минимум проверяется при загрузке. Сплошная линия означает, что ключ родителя входит в первичный ключ дочерней таблицы.

| Что хранится | Таблицы |
|---|---|
| Месторождения, залежи и пласты | `field`, `reservoir`, `formation` |
| Подсчётные объекты и периоды действия их состава | `calc_object`, `calc_object_composition` |
| Виды сырья, единицы измерения и категории | `resource_type`, `reserve_category` |
| Начальные запасы, накопленная добыча и остатки | `reserve_line` |

Нефть и конденсат учитываются в тыс. т, газ — в млн м³. Итоги рассчитываются отдельно по видам сырья. [Диаграмма таблиц и ключей](docs/03_models.md#физическая-модель-данных-фмд).

## Учебный набор

В `reserve_line` загружаются **6 956 оценок** по 501 объекту на 80 условных месторождениях. Даты состояния охватывают 2018–2025 годы. Для каждого объекта есть от трёх до восьми дат. В 2023 году у 111 объектов изменился состав.

| Сырьё | Строк оценок | Единица |
|---|---:|---|
| Нефть | 2 219 | тыс. т |
| Газ | 3 251 | млн м³ |
| Газовый конденсат | 1 486 | тыс. т |

В [описании набора](data/README.md) приведены допущения генератора и пример изменения оценки при замене пласта.

## Индексы и планы выполнения

После чистой загрузки на локальном PostgreSQL 19.0 выполнены [три запроса](queries/02_explain.sql) до и после добавления индексов. В базе 501 подсчётный объект и 6 956 оценок. Перед каждой серией выполнен `ANALYZE`. Основные ключи и ограничения оставались включёнными. Планировщик выбирал способ чтения самостоятельно.

| Операция | Индекс | План чтения до → после | Медиана времени до → после, мс | Обращения к буферам до → после |
|---|---|---|---:|---:|
| A. Поиск ПО-001-03 | B-tree по `calc_object.name` | Seq Scan → Index Scan | 0,012 → 0,003 | 4 → 3 |
| B. Нефть, категория B1, 31.12.2025 | Составной B-tree по `resource_type_id, category_id, as_of_date` | Seq Scan → Bitmap Heap Scan | 0,144 → 0,012 | 68 → 14 |
| C. Суммы по месторождениям и видам сырья на 31.12.2022 | BRIN по `reserve_line.as_of_date` | Seq Scan → Bitmap Heap Scan | 0,303 → 0,227 | 70 → 18 |

**Наибольшее сокращение времени дал составной индекс.** В запросе B из 6 956 оценок подошли 52. До индекса сервер отбросил 6 904 строки при просмотре таблицы. После создания индекса он выбрал нужные строки на десяти страницах таблицы. В запросе A поиск объекта по имени тоже ускорился, но на небольшой таблице выигрыш составил всего 0,009 мс.

Для запроса C важен порядок загрузки данных. Генератор записывает оценки по возрастанию даты. BRIN хранит границы дат для каждых двух страниц. Для 1 050 оценок указанной даты хватило 12 страниц таблицы из 66. При повторной проверке PostgreSQL отбросил 234 строки с другими датами. После группировки получено 148 итогов. Если оценки за разные годы перемешаны, польза BRIN может снизиться. При отдельном замере после миграции существующей базы для C планировщик оставил Seq Scan в обоих случаях (132 обращения к буферам, медианы 0,323 и 0,321 мс).

Двусторонняя проверка через `EXCEPT ALL` подтвердила совпадение всех строк до и после добавления индексов для каждого из трёх запросов.

После прогрева выполнено семь серий. Время — медиана `Execution Time` отдельно для каждого столбца. Обращения к кэшу взяты из `Buffers: shared hit` верхнего узла без суммирования дочерних узлов. Во всех семи сериях эти числа совпали. На таком объёме время зависит от прогрева, нагрузки и версии PostgreSQL. См. [результаты семи серий и полные планы всех серий](queries/explain_results.txt) и [порядок повторения](queries/README.md).

## Режим чтения в DBeaver

Вход остаётся административным. Для защиты от случайной правки откройте SQL-редактор и выполните обе команды в том же соединении, где будете работать с данными.

```sql
SET ROLE oil_gas_reserves_reader;
SELECT current_user;
```

Если результат равен `oil_gas_reserves_reader`, текущая роль может читать таблицы схем `reserves`, `normalization` и `mart`. Вставка, изменение, удаление строк и очистка таблиц запрещены. Другие соединения, включая отдельный редактор данных, сохраняют свои права. После переподключения включите роль заново.

Для возврата к административным операциям в этом соединении выполните `RESET ROLE;`. [Установка и границы защиты](ddl/README.md#роль-чтения).

## Расчёт остатков

В DBeaver откройте **reserves → Представления → reserve_balance**. Таблица `reserve_line` хранит два начальных значения и накопленную добычу. Представление добавляет оба остатка при чтении. В витрине `mart.fact_reserve` PostgreSQL рассчитывает остатки при записи.

Остаточные геологические запасы равны начальным геологическим за вычетом накопленной добычи. Остаточные извлекаемые запасы получают тем же способом из начальных извлекаемых. Все величины относятся к одному объекту, виду сырья, категории и дате. Накопленную добычу за разные даты не суммируют.

Допущение: в учебном наборе добычу относят только к категории А. Для остальных категорий она равна нулю. Это условие генератора, а не правило геологического учёта. Например, по объекту ПО-001-01 на 31.12.2025 для нефти категории А начальные запасы составляют 2 929,563 и 1 234,194 тыс. т. При накопленной добыче 449,962 тыс. т остаётся 2 479,601 тыс. т геологических и 784,232 тыс. т извлекаемых запасов. [Методика генерации](data/README.md).

## Запуск актуальной модели

Если учебная база уже существует, сначала сохраните резервную копию. Для версии `0510104` с таблицей `calc_object_reservoir` используйте [переход на локальные номера](ddl/README.md#переход-на-локальные-номера). Для версии `06f52d5` с полями `geological` и `recoverable` в `reserves.reserve_line` используйте [добавление добычи и остатков](ddl/README.md#добавление-добычи-и-остатков). Выберите только один путь. После перехода [обновите учебную ведомость](ddl/README.md#сверка-после-миграции).

Для существующей модели с накопленной добычей и строковыми полями `text` предусмотрен [переход на varchar](ddl/README.md#переход-с-text-на-varchar).

Для новой базы выберите один способ установки. Команды рассчитаны на запуск из корня проекта в отдельной учебной базе. Для локальной установки нужны PostgreSQL 15 или новее с доступным расширением `btree_gist`, клиент `psql` и права администратора для создания роли чтения. В Docker установка выполняется от пользователя `coursework`.

```text
git clone https://github.com/GarifAlex/oil-gas-reserves-db.git
cd oil-gas-reserves-db
```

### Локальный PostgreSQL

В macOS с Postgres.app, если терминал не находит `psql`, добавьте каталог утилит в путь текущего сеанса.

```text
export PATH="/Applications/Postgres.app/Contents/Versions/latest/bin:$PATH"
```

Для новой локальной базы PostgreSQL выполните команды из корня репозитория. Если база `oil_gas_reserves` уже создана, пропустите первую команду.

```text
createdb oil_gas_reserves
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/01_reference.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/02_generate.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/02_normalization.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -1 -f queries/01_indexes.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/03_reader.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/09_change_pct.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f mart/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f mart/02_load.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/02_data.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/03_normalization.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/04_queries.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/05_reader.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/06_change_pct.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/07_mart.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/03_compare.sql
```

### Docker Compose

Для запуска в Docker используйте `docker compose up -d --wait`. При первом запуске с пустым томом `reserves_db` контейнер создаст схему `reserves`, заполнит справочники, загрузит оценки, подготовит пример в схеме `normalization` и создаст три индекса, роль чтения и функцию расчёта изменения запасов. Затем он загрузит витрину `mart`.

Если том уже содержит схему и справочники из пункта 5, выполните оставшиеся шаги в работающем контейнере. Для базы с оценками и примером нормализации выполните команды начиная с установки индексов.

```text
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < data/02_generate.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < ddl/02_normalization.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves -1 -f /coursework/queries/01_indexes.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < ddl/03_reader.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < queries/09_change_pct.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < mart/01_schema.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < mart/02_load.sql
```

Проверки в контейнере выполняются отдельно.

```text
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/01_schema.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/02_data.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/03_normalization.sql
docker compose exec -T -w /coursework db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/04_queries.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/05_reader.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/06_change_pct.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/07_mart.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves -f /coursework/queries/03_compare.sql
```

### Проверка установки

Для проверки отчётов выполните [пример из витрины](mart/03_report.sql). Для ПО-001-03 за 2023 год ожидается изменение −5,97 % и признак `same_composition = false`. Все пять [аналитических запросов](queries/README.md#пункт-8-бизнес-вопросы) можно открыть в DBeaver после установки функции пункта 9.

В DBeaver откройте **oil_gas_reserves → Схемы → reserves → Таблицы**. Для локального сервера используется порт 5432, для Docker по умолчанию 5433. После установки в справочниках три вида сырья и пять категорий.

Для [показа нормализации](docs/04_normalization.md#как-показать-пример-в-dbeaver) откройте **Схемы → normalization → Таблицы**. В каждой из семи таблиц от 100 до 2 708 строк. Для демонстрации добавлены 20 условных месторождений только в `normalization`. Справочники сырья и категорий используются из `reserves`. В узле «Представления» результат `check_result` должен показывать 2 708 исходных и 2 708 восстановленных строк без расхождений. Повторный запуск `ddl/02_normalization.sql` перезаполняет демонстрационные таблицы.

Тест схемы откатывает пробные изменения. Тест данных работает только на чтение и сравнивает содержимое таблиц с контрольным набором. При повторном запуске генератор сохраняет существующие оценки. Сравнение планов временно снимает три индекса в транзакции и восстанавливает их откатом. Запускайте его в учебной базе без параллельной работы с таблицами.

В **mart → Таблицы** находятся 6 956 фактов и три измерения. После изменения источника повторите [загрузку витрины](mart/02_load.sql). Она заменяет содержимое четырёх таблиц схемы `mart` в одной транзакции.

## Архив

[Прежняя версия курсовой](archive/README.md) сохранена отдельно. Для запуска схемы `reserves` все команды выполняются из корня репозитория.
