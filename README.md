# База данных запасов углеводородов по месторождениям

Курсовой проект на PostgreSQL. В схеме `reserves` хранятся оценки первоначальных геологических и извлекаемых запасов нефти, газа и газового конденсата. Выполнены пункты 1–6 [требований курсовой работы](docs/checklist.md).

## Материалы курсовой

| Пункт | Результат |
|---|---|
| 1 | [Описание предметной области и пять бизнес-вопросов](docs/01_domain.md) |
| 2 | [Восемь сущностей, связи и границы модели](docs/02_entities.md) |
| 3 | [Концептуальная, логическая и физическая модели](docs/03_models.md) |
| 4 | [Пример нормализации ведомости и проверка 3НФ](docs/04_normalization.md) · [Таблицы для DBeaver](ddl/02_normalization.sql) · [Три аномалии](tests/03_normalization.sql) |
| 5 | [DDL и ограничения целостности](ddl/README.md) · [Справочники](data/README.md) · [Тесты](tests/01_schema.sql) |
| 6 | [Генератор учебных данных](data/02_generate.sql) · [Распределение оценок](data/README.md) · [Проверка данных](tests/02_data.sql) |

## Как устроен учёт

Одна строка `reserve_line` содержит оценку для одного подсчётного объекта, вида сырья, категории и даты состояния. В таблице `calc_object_reservoir` отдельно хранится история вхождения пар «залежь — пласт» в состав объекта. Если в объект входят два пласта, его оценку включают в итог по месторождению один раз.

| Что хранится | Таблицы |
|---|---|
| Месторождения, залежи и пласты | `field`, `reservoir`, `formation` |
| Подсчётные объекты и периоды действия их состава | `calc_object`, `calc_object_reservoir` |
| Виды сырья, единицы измерения и категории | `resource_type`, `reserve_category` |
| Геологические и извлекаемые запасы | `reserve_line` |

Нефть и конденсат учитываются в тыс. т, газ — в млн м³. Итоги рассчитываются отдельно по видам сырья. [Диаграмма таблиц и ключей](docs/03_models.md#физическая-модель-данных-фмд).

## Учебный набор

В `reserve_line` загружаются **6 956 оценок** по 501 объекту на 80 условных месторождениях. Даты состояния охватывают 2018–2025 годы. Для каждого объекта есть от трёх до восьми дат. В 2023 году у 111 объектов изменился состав.

| Сырьё | Строк оценок | Единица |
|---|---:|---|
| Нефть | 2 219 | тыс. т |
| Газ | 3 251 | млн м³ |
| Газовый конденсат | 1 486 | тыс. т |

В [описании набора](data/README.md) приведены допущения генератора и пример изменения оценки при замене пласта.

## Запуск актуальной модели

### Локальный PostgreSQL

В macOS с Postgres.app, если терминал не находит `psql`, добавьте каталог утилит в путь текущего сеанса.

```bash
export PATH="/Applications/Postgres.app/Contents/Versions/latest/bin:$PATH"
```

Для новой локальной базы PostgreSQL выполните команды из корня репозитория. Если база `oil_gas_reserves` уже создана, пропустите первую команду.

```bash
createdb oil_gas_reserves
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/01_reference.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/02_generate.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/02_normalization.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/02_data.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f tests/03_normalization.sql
```

### Docker Compose

Для запуска в Docker используйте `docker compose up -d --wait`. При первом запуске с пустым томом `reserves_db` контейнер создаст схему `reserves`, заполнит справочники, загрузит оценки и подготовит пример в схеме `normalization`.

Если том уже содержит схему и справочники из пункта 5, выполните оставшиеся шаги в работающем контейнере. Если оценки уже загружены, достаточно второй команды.

```bash
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < data/02_generate.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < ddl/02_normalization.sql
```

Проверки в контейнере выполняются отдельно.

```bash
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/01_schema.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/02_data.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U coursework -d oil_gas_reserves < tests/03_normalization.sql
```

### Проверка установки

В DBeaver откройте **oil_gas_reserves → Схемы → reserves → Таблицы**. Для локального сервера используется порт 5432, для Docker по умолчанию 5433. После установки в справочниках три вида сырья и пять категорий.

Для [показа нормализации](docs/04_normalization.md#как-показать-пример-в-dbeaver) откройте **Схемы → normalization → Таблицы**. В каждой из семи таблиц от 100 до 2 708 строк. Для демонстрации добавлены 20 условных месторождений только в `normalization`. Справочники сырья и категорий используются из `reserves`. В узле «Представления» результат `check_result` должен показывать 2 708 исходных и 2 708 восстановленных строк без расхождений. Повторный запуск `ddl/02_normalization.sql` перезаполняет демонстрационные таблицы.

Тест схемы откатывает пробные изменения. Тест данных работает только на чтение и сравнивает содержимое таблиц с контрольным набором. При повторном запуске генератор сохраняет существующие оценки. Следующие этапы — [индексы, запросы и функция](queries/README.md) и [аналитическая витрина](mart/README.md).

## Архив

[Прежняя версия курсовой](archive/README.md) сохранена отдельно. Для запуска схемы `reserves` все команды выполняются из корня репозитория.
