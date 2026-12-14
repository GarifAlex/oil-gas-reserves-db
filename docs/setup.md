# Запуск и проверка учебной базы

[Главная страница](../README.md) · [Требования](checklist.md) · [Тесты](../tests/README.md) · [Миграции](../ddl/migrations/README.md)

Все команды терминала выполняются из корня проекта. Если репозиторий ещё не скачан, выполните

```text
git clone https://github.com/GarifAlex/oil-gas-reserves-db.git
cd oil-gas-reserves-db
```

| Состояние | Действие |
|---|---|
| Базы ещё нет | Выберите [локальный PostgreSQL](#локальный-postgresql) или [Docker](#docker-compose) |
| База заполнена и готова к защите | [Откройте DBeaver](#подключение-в-dbeaver). Для сверки достаточно [проверок](../tests/README.md) |
| Установка прервалась | Устраните причину ошибки и продолжите с [незавершённого шага](#порядок-загрузки) |
| Сохранилась прежняя структура | Сначала сохраните резервную копию и [определите версию схемы](../ddl/migrations/README.md) |

## Локальный PostgreSQL

Нужны PostgreSQL 15 или новее, клиент `psql`, доступное расширение `btree_gist` и права на создание базы, расширения и роли.

В macOS с Postgres.app, если терминал не находит `psql`, добавьте каталог утилит в путь текущего сеанса.

```text
export PATH="/Applications/Postgres.app/Contents/Versions/latest/bin:$PATH"
```

Для новой базы выполните команды ниже. Если пустая база уже создана, пропустите первую команду.

```text
createdb oil_gas_reserves
psql -X -d oil_gas_reserves -f ddl/install.sql
psql -X -d oil_gas_reserves -f tests/run.sql
```

[Установщик](../ddl/install.sql) вызывает девять файлов по порядку. Он останавливается при первой ошибке. Успешно завершённые этапы сохраняются. Если уже есть схема `reserves`, `normalization` или `mart`, установщик остановится до внесения изменений. Команды `\ir` обрабатывает клиент `psql`, поэтому установщик и [общий тест](../tests/run.sql) запускают в терминале.

## Docker Compose

При первом запуске с пустым томом контейнер PostgreSQL 15.20 выполняет шаги установки из [compose.yaml](../compose.yaml).

```text
docker compose up -d --wait
docker compose exec -T -w /coursework db psql -X -U coursework -d oil_gas_reserves -f tests/run.sql
```

Для остановки используйте `docker compose stop`. При следующем запуске с тем же томом данные сохраняются. Контейнер повторно не загружает SQL-файлы. Если порт 5433 занят, задайте другой порт через `COURSEWORK_DB_PORT` и укажите его в DBeaver.

## Подключение в DBeaver

Откройте **Новое соединение → PostgreSQL** и выберите параметры своего варианта установки.

| Параметр | Локальный PostgreSQL | Docker Compose |
|---|---|---|
| Сервер | `localhost` | `localhost` |
| Порт по умолчанию | `5432` | `5433` |
| База | `oil_gas_reserves` | `oil_gas_reserves` |
| Пользователь | Ваша локальная роль PostgreSQL | `coursework` |
| Пароль | По настройкам локального сервера | Значение `COURSEWORK_DB_PASSWORD`, по умолчанию `coursework` |

Нажмите **Проверить соединение → Готово**. Раскройте **Базы данных → oil_gas_reserves → Схемы**. Если соединение уже было открыто, обновите дерево клавишей F5.

## Режим чтения в DBeaver

Вход остаётся административным. Для защиты от случайной правки откройте SQL-редактор и выполните обе команды в том же соединении, где будете работать с данными.

```sql
SET ROLE oil_gas_reserves_reader;
SELECT current_user;
```

Если результат равен `oil_gas_reserves_reader`, текущая роль может читать таблицы схем `reserves`, `normalization` и `mart`. Вставка, изменение, удаление строк и очистка таблиц запрещены. Другие соединения, включая отдельный редактор данных, сохраняют свои права. После переподключения включите роль заново.

Для возврата к административным операциям в этом соединении выполните `RESET ROLE;`. [Установка и границы защиты](../ddl/README.md#роль-чтения).

## Проверка установки

| Что открыть в DBeaver | Ожидаемый результат на учебном наборе |
|---|---|
| `reserves → Таблицы → reserve_line` | 6 956 оценок, 501 объект, 80 месторождений |
| `reserves → Представления → reserve_balance` | Начальные запасы, накопленная добыча и [два расчётных остатка](03_models.md#как-рассчитываются-остатки) |
| `normalization → Представления → check_result` | 2 708 исходных и 2 708 восстановленных строк. Пропущенных и лишних строк нет |
| `mart → Таблицы → fact_reserve` | 6 956 фактов. Отдельно в схеме находятся три измерения |

В SQL-редакторе можно выполнить [пять аналитических запросов](../queries/README.md#пункт-8-бизнес-вопросы) и [отчёт из витрины](../mart/03_report.sql). Для ПО-001-03 за 2023 год ожидаются изменение −5,97 % и `same_composition = false`.

## Порядок загрузки

Подробные команды нужны для поэтапной установки или повторной загрузки отдельных частей. Выполняйте только нужные шаги от имени администратора. Перед обновлением сохраните копию базы. Генератор сохраняет существующие оценки. Скрипт `ddl/02_normalization.sql` перезаполняет семь демонстрационных таблиц, а `mart/02_load.sql` заменяет содержимое четырёх таблиц витрины.

### Файлы для локальной базы

```text
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/01_reference.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f data/02_generate.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/02_normalization.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -1 -f queries/01_indexes.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f ddl/03_reader.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f queries/09_change_pct.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f mart/01_schema.sql
psql -X -v ON_ERROR_STOP=1 -d oil_gas_reserves -f mart/02_load.sql
```

### Дозагрузка в Docker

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

После загрузки выполните [проверки](../tests/README.md). [Сравнение планов](../queries/README.md#как-повторить-сравнение) запускается отдельно.
