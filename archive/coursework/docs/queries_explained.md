# Пять запросов для защиты

Все примеры результатов ниже получены из чистой базы проекта на PostgreSQL 15.20. Названия месторождений взяты из географического справочника проекта. Количества и документы принадлежат учебному набору.

[Файл с пятью запросами](../queries/business_questions.sql) можно выполнить целиком. В DBeaver выполните скрипт через **Execute SQL Script**. Если запускаете Q1 или Q2 отдельно, сначала выполните общую подготовку в том же сеансе. В конце полного скрипта временное представление удаляется. Q3–Q5 можно запускать по одному.

## Общая подготовка для Q1 и Q2

```sql
-- Общая подготовка для Q1 и Q2. WHERE оставляет утверждённые версии
-- на нужную дату, ORDER BY и LIMIT выбирают выпуск с наибольшим номером.
-- Представление временное. Для запуска Q1 или Q2 отдельно сначала
-- выполните этот блок в том же SQL-сеансе.
CREATE OR REPLACE TEMP VIEW business_current_version AS
SELECT id, as_of_date, version_no
FROM coursework.assessment_version
WHERE as_of_date = DATE '2025-12-31'
  AND status = 'APPROVED'
ORDER BY version_no DESC
LIMIT 1;
```

`WHERE` отбирает утверждённые версии на одну дату. Сортировка по номеру от большего к меньшему ставит последнюю утверждённую версию первой. `LIMIT 1` берёт только её. Временное представление даёт двум запросам один источник и позволяет поменять дату один раз.

## Q1. Сколько осталось запасов по месторождениям и видам сырья?

```sql
-- Q1. Сколько остаточных извлекаемых запасов по месторождениям и видам сырья?
-- Соединяем единственный выпуск с позициями, затем берём названия
-- месторождения, сырьё и его единицу из справочников. WHERE оставляет
-- остаточный показатель. GROUP BY собирает итог SUM для каждой пары
-- месторождения и сырья в выбранном выпуске.
SELECT v.as_of_date, v.version_no, f.code AS field_code, f.name AS field_name,
       c.code AS commodity, u.code AS unit, sum(s.quantity) AS quantity
FROM pg_temp.business_current_version AS v
JOIN coursework.reserve_snapshot AS s ON s.version_id = v.id
JOIN coursework.field AS f ON f.id = s.field_id
JOIN coursework.commodity AS c ON c.id = s.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_metric AS m ON m.id = s.metric_id
WHERE m.code = 'REC_REMAINING'
GROUP BY v.as_of_date, v.version_no, f.id, c.code, u.code
ORDER BY f.code, c.code;
```

1. Берём выпуск из `business_current_version`. По его `id` находим позиции в `reserve_snapshot`.
2. Соединяем позицию с месторождением и сырьём по идентификаторам. Из справочника единиц получаем `t` для нефти или `thousand_m3` для газа.
3. Оставляем `REC_REMAINING`. `GROUP BY` собирает отдельную группу на каждую пару месторождения и сырья, а `sum` складывает количества внутри группы.

| Дата / версия | Месторождение | Сырьё | Единица | Количество |
|---|---|---|---|---:|
| 31.12.2025 / 2 | Уренгойское | COND | t | 0 |
| 31.12.2025 / 2 | Уренгойское | GAS | thousand_m3 | 32 000 |
| 31.12.2025 / 2 | Ромашкинское | OIL | t | 11 300 |

**На защите 1. Оставить только Ромашкинское. Замените WHERE в Q1.**

```sql
WHERE m.code = 'REC_REMAINING'
  AND f.code = 'NORTH'
```

**На защите 2. Выбрать версию через ROW_NUMBER. Замените общую подготовку, Q1 выполните как обычно.**

```sql
CREATE OR REPLACE TEMP VIEW business_current_version AS
SELECT id, as_of_date, version_no
FROM (
  SELECT id, as_of_date, version_no,
         row_number() OVER (PARTITION BY as_of_date ORDER BY version_no DESC) AS position
  FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31'
    AND status = 'APPROVED'
) AS ranked_versions
WHERE position = 1;
```

Внутренний запрос нумерует утверждённые версии по убыванию номера. Внешний оставляет строку с номером 1.

## Q2. Из каких объектов и категорий складывается остаток нефти?

```sql
-- Q2. Как распределены остатки нефти в Ромашкинском месторождении?
-- По паре (field_id, object_no) берём объект. Справочники дают категорию,
-- сырьё и единицу. WHERE ограничивает месторождение, сырьё и показатель.
-- Строки уже имеют нужную детализацию, поэтому суммирование не требуется.
SELECT v.as_of_date, v.version_no, o.code AS object_code, o.name AS object_name,
       rc.code AS category, c.code AS commodity, u.code AS unit, s.quantity
FROM pg_temp.business_current_version AS v
JOIN coursework.reserve_snapshot AS s ON s.version_id = v.id
JOIN coursework.counting_object AS o USING (field_id, object_no)
JOIN coursework.field AS f ON f.id = s.field_id
JOIN coursework.commodity AS c ON c.id = s.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_category AS rc ON rc.id = s.category_id
JOIN coursework.reserve_metric AS m ON m.id = s.metric_id
WHERE f.code = 'NORTH'
  AND c.code = 'OIL'
  AND m.code = 'REC_REMAINING'
ORDER BY o.code, rc.code;
```

1. Используем тот же утверждённый выпуск. `USING (field_id, object_no)` проверяет совпадение обоих полей ключа объекта. Номера объектов могут повторяться в разных месторождениях.
2. По справочникам получаем коды объекта, категории, сырья и единицы. В `WHERE` задаём `NORTH`, `OIL` и `REC_REMAINING`.
3. Берём количество из каждой позиции. Поэтому вывод виден по объектам и категориям, а сумма этих строк соответствует нефтяному итогу Q1.

| Объект | Категория | Количество, т |
|---|---|---:|
| N1 | A | 8 400 |
| N2 | B1 | 2 900 |

**На защите 1. Оставить категорию A. Замените WHERE в Q2.**

```sql
WHERE f.code = 'NORTH'
  AND c.code = 'OIL'
  AND m.code = 'REC_REMAINING'
  AND rc.code = 'A'
```

**На защите 2. Показать самые большие остатки первыми. Замените ORDER BY.**

```sql
ORDER BY s.quantity DESC, o.code, rc.code;
```

## Q3. Как изменились запасы между отчётными датами?

```sql
-- Q3. Как изменились остатки нефти по сравнению с предыдущей отчётной датой?
-- latest_versions оставляет последнюю утверждённую версию на каждую дату.
-- Коррелированный подзапрос ищет MAX только для даты внешней строки v.
-- daily_totals берёт коды месторождения, сырья, единицы и показателя из
-- справочников. LEFT JOIN сохраняет дату, даже если на неё нет позиций.
-- GROUP BY считает итог по дате. LAG берёт предыдущий итог по порядку дат.
WITH latest_versions AS (
  SELECT v.id, v.as_of_date, v.version_no
  FROM coursework.assessment_version AS v
  WHERE v.status = 'APPROVED'
    AND v.as_of_date BETWEEN DATE '2024-01-01' AND DATE '2025-12-31'
    AND v.version_no = (
      SELECT max(candidate.version_no)
      FROM coursework.assessment_version AS candidate
      WHERE candidate.as_of_date = v.as_of_date
        AND candidate.status = 'APPROVED'
    )
), daily_totals AS (
  SELECT v.as_of_date, v.version_no, f.code AS field_code,
         c.code AS commodity, u.code AS unit, sum(s.quantity) AS quantity
  FROM latest_versions AS v
  JOIN coursework.field AS f ON f.code = 'NORTH'
  JOIN coursework.commodity AS c ON c.code = 'OIL'
  JOIN coursework.unit AS u ON u.id = c.unit_id
  JOIN coursework.reserve_metric AS m ON m.code = 'REC_REMAINING'
  LEFT JOIN coursework.reserve_snapshot AS s
    ON s.version_id = v.id
   AND s.field_id = f.id
   AND s.commodity_id = c.id
   AND s.metric_id = m.id
  GROUP BY v.as_of_date, v.version_no, f.code, c.code, u.code
)
SELECT as_of_date, version_no, field_code, commodity, unit, quantity,
       quantity - lag(quantity) OVER (ORDER BY as_of_date) AS change_quantity
FROM daily_totals
ORDER BY as_of_date;
```

1. Первый CTE `latest_versions` выбирает выпуски за период. Для каждой строки `v` подзапрос ищет наибольший утверждённый номер на её дату. Ссылка `candidate.as_of_date = v.as_of_date` делает подзапрос коррелированным.
2. `daily_totals` подбирает по справочникам нужные месторождение, сырьё и показатель. `LEFT JOIN` сохраняет отчётную дату, даже если на неё нет подходящих позиций. В этом случае `sum(s.quantity)` возвращает `NULL`.
3. `LAG` смотрит на одну строку назад после сортировки по дате. Из текущего количества вычитаем предыдущее. В первой строке пары для сравнения нет.

| Дата | Версия | Остаток нефти, т | Изменение, т |
|---|---:|---:|---:|
| 31.12.2024 | 1 | 11 200 | NULL |
| 31.12.2025 | 2 | 11 300 | 100 |

**На защите 1. Заменить LAG на LEAD. Замените последний SELECT после daily_totals.**

```sql
SELECT as_of_date, version_no, field_code, commodity, unit, quantity,
       lead(quantity) OVER (ORDER BY as_of_date) - quantity AS change_to_next
FROM daily_totals
ORDER BY as_of_date;
```

Разница с будущей датой получается вычитанием текущей величины из следующей. `NULL` теперь у последней строки.

**На защите 2. Добавить PARTITION BY commodity_id. Замените всё начиная с закрывающей скобки latest_versions.**

```sql
), daily_totals AS (
  SELECT v.as_of_date, v.version_no, f.code AS field_code,
         c.id AS commodity_id, c.code AS commodity, u.code AS unit,
         sum(s.quantity) AS quantity
  FROM latest_versions AS v
  JOIN coursework.field AS f ON f.code = 'NORTH'
  CROSS JOIN coursework.commodity AS c
  JOIN coursework.unit AS u ON u.id = c.unit_id
  JOIN coursework.reserve_metric AS m ON m.code = 'REC_REMAINING'
  LEFT JOIN coursework.reserve_snapshot AS s
    ON s.version_id = v.id
   AND s.field_id = f.id
   AND s.commodity_id = c.id
   AND s.metric_id = m.id
  GROUP BY v.as_of_date, v.version_no, f.code, c.id, c.code, u.code
)
SELECT as_of_date, version_no, field_code, commodity, unit, quantity,
       quantity - lag(quantity) OVER (
         PARTITION BY commodity_id ORDER BY as_of_date
       ) AS change_quantity
FROM daily_totals
ORDER BY commodity, as_of_date;
```

Теперь у каждого вида сырья свой ряд дат. `PARTITION BY` не позволяет сравнить, например, нефть с газом. Пустые сочетания даты и сырья остаются в выдаче с `NULL` благодаря `LEFT JOIN`.

**На защите 3. Показать процент и накопительный итог изменений. Замените последний SELECT после daily_totals.**

```sql
SELECT as_of_date, quantity,
       coursework.reserve_change_percent(previous_quantity, quantity) AS change_percent,
       sum(quantity - previous_quantity) OVER (
         ORDER BY as_of_date ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS cumulative_change
FROM (
  SELECT as_of_date, quantity,
         lag(quantity) OVER (ORDER BY as_of_date) AS previous_quantity
  FROM daily_totals
) AS totals_with_previous
ORDER BY as_of_date;
```

Процент вычисляется относительно предыдущей даты. Накопительный показатель суммирует изменения между соседними датами. Он демонстрирует рамку `ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`. Для первой даты изменение ещё отсутствует. На второй накоплен прирост 100 т. Сами снимки запасов по датам складывать нельзя, иначе остаток учитывается повторно.

## Q4. Какие позиции изменились между версиями на одну дату?

```sql
-- Q4. Какие позиции добавились, исчезли или изменились между версиями 1 и 2?
-- К строкам запасов присоединяем выпуск и отбираем две утверждённые версии
-- на одну дату. Сравнение возможно, только если найдены обе версии.
-- GROUP BY собирает строку по полному ключу без номера версии.
-- MAX с FILTER переносит единственный объём из каждой версии в свою колонку.
-- NULL означает отсутствие позиции, IS DISTINCT FROM оставляет различия.
-- Справочники превращают идентификаторы позиции в коды и единицу.
WITH selected_versions AS (
  SELECT id, version_no
  FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31'
    AND status = 'APPROVED'
    AND version_no IN (1, 2)
), quantities_by_position AS (
  SELECT s.field_id, s.object_no, s.commodity_id, s.category_id, s.metric_id,
         max(s.quantity) FILTER (WHERE v.version_no = 1) AS previous_quantity,
         max(s.quantity) FILTER (WHERE v.version_no = 2) AS current_quantity
  FROM coursework.reserve_snapshot AS s
  JOIN selected_versions AS v ON v.id = s.version_id
  WHERE (SELECT count(*) FROM selected_versions) = 2
  GROUP BY s.field_id, s.object_no, s.commodity_id, s.category_id, s.metric_id
)
SELECT f.code AS field_code, o.code AS object_code, c.code AS commodity,
       rc.code AS category, m.code AS metric, u.code AS unit,
       p.previous_quantity, p.current_quantity,
       p.current_quantity - p.previous_quantity AS change_quantity,
       CASE
         WHEN p.previous_quantity IS NULL THEN 'добавлено'
         WHEN p.current_quantity IS NULL THEN 'исключено'
         ELSE 'изменено'
       END AS change_type
FROM quantities_by_position AS p
JOIN coursework.counting_object AS o USING (field_id, object_no)
JOIN coursework.field AS f ON f.id = o.field_id
JOIN coursework.commodity AS c ON c.id = p.commodity_id
JOIN coursework.unit AS u ON u.id = c.unit_id
JOIN coursework.reserve_category AS rc ON rc.id = p.category_id
JOIN coursework.reserve_metric AS m ON m.id = p.metric_id
WHERE p.previous_quantity IS DISTINCT FROM p.current_quantity
ORDER BY f.code, o.code, c.code, rc.code, m.code;
```

1. `selected_versions` берёт версии 1 и 2. Если в результате осталась только одна версия, сравнение не строится.
2. `GROUP BY` собирает одну строку на ключ позиции. `MAX(...) FILTER (WHERE ...)` раскладывает количество по двум колонкам. В каждой версии по ключу может быть только одна строка, поэтому `MAX` переносит её значение, а при отсутствии позиции даёт `NULL`.
3. `IS DISTINCT FROM` оставляет изменения, включая случаи, когда одна сторона `NULL`. `CASE` подписывает изменение, а справочники дают названия и единицу.

| Объект | Категория | Показатель | Версия 1, т | Версия 2, т | Изменение |
|---|---|---|---:|---:|---|
| N1 | A | REC_REMAINING | 7 700 | 8 400 | изменено на 700 т |
| N2 | B1 | REC_REMAINING | NULL | 2 900 | добавлено |
| N2 | C1 | REC_REMAINING | 2 800 | NULL | исключено |

Всего запрос вернул девять строк. В таблице показан остаточный показатель для трёх изменившихся ключей.

**На защите 1. Анализировать только остаточный показатель. Замените финальные WHERE и ORDER BY, фильтр выбора версий сохраните.**

```sql
WHERE p.previous_quantity IS DISTINCT FROM p.current_quantity
  AND m.code = 'REC_REMAINING'
ORDER BY f.code, o.code, c.code, rc.code, m.code;
```

**На защите 2. Оставить только исключённые позиции. Замените финальные WHERE и ORDER BY.**

```sql
WHERE p.current_quantity IS NULL
ORDER BY f.code, o.code, c.code, rc.code, m.code;
```

У исключённого ключа число есть в версии 1, а в версии 2 его нет. Нулевое количество в версии 2 остаётся числом.

## Q5. Как утверждён выпуск и изменилась ли редакция ПТД?

```sql
-- Q5. Какой протокол у последнего выпуска и изменилась ли редакция ПТД?
-- Нужна только таблица выпусков. WHERE оставляет утверждённые версии
-- выбранной даты, а LAG по номеру версии берёт предыдущий номер и ПТД.
-- После вычисления окна выбираем последнюю строку. CASE даёт NULL,
-- когда предыдущей версии нет. IS DISTINCT FROM учитывает пустую ссылку.
WITH version_history AS (
  SELECT as_of_date, version_no, document_ref, approved_on, ptd_ref,
         lag(version_no) OVER version_order AS previous_version_no,
         lag(ptd_ref) OVER version_order AS previous_ptd_ref
  FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31'
    AND status = 'APPROVED'
  WINDOW version_order AS (ORDER BY version_no)
)
SELECT as_of_date, version_no, document_ref, approved_on, ptd_ref,
       previous_version_no, previous_ptd_ref,
       CASE
         WHEN previous_version_no IS NOT NULL THEN ptd_ref IS DISTINCT FROM previous_ptd_ref
       END AS ptd_changed
FROM version_history
ORDER BY version_no DESC
LIMIT 1;
```

1. Читаем `assessment_version` и оставляем утверждённые версии одной даты.
2. `WINDOW version_order` один раз задаёт сортировку по номеру версии. Два вызова `LAG` используют её, чтобы взять номер и ПТД из предыдущей строки.
3. Сравнение `IS DISTINCT FROM` учитывает отсутствующую ссылку на ПТД. `CASE` оставляет `NULL`, если предыдущей версии нет. `ORDER BY ... DESC LIMIT 1` выполняется после окна и оставляет последнюю версию.

| Дата состояния | Версия | Протокол / дата утверждения | ПТД раньше | ПТД сейчас | Изменилась |
|---|---:|---|---|---|---|
| 31.12.2025 | 2 | У-2026/02 / 10.03.2026 | ПТД-У/01, ред. 1 | ПТД-У/01, ред. 2 | да |

**На защите 1. Показать историю всех утверждений за дату. Замените последние ORDER BY и LIMIT.**

```sql
ORDER BY version_no;
```

**На защите 2. Сделать тот же запрос без CTE. Замените весь Q5.**

```sql
SELECT v.as_of_date, v.version_no, v.document_ref, v.approved_on, v.ptd_ref,
       v.previous_version_no, v.previous_ptd_ref,
       CASE
         WHEN v.previous_version_no IS NOT NULL THEN v.ptd_ref IS DISTINCT FROM v.previous_ptd_ref
       END AS ptd_changed
FROM (
  SELECT as_of_date, version_no, document_ref, approved_on, ptd_ref,
         lag(version_no) OVER version_order AS previous_version_no,
         lag(ptd_ref) OVER version_order AS previous_ptd_ref
  FROM coursework.assessment_version
  WHERE as_of_date = DATE '2025-12-31'
    AND status = 'APPROVED'
  WINDOW version_order AS (ORDER BY version_no)
) AS v
ORDER BY v.version_no DESC
LIMIT 1;
```

Здесь расчёт окна находится в подзапросе `FROM`, а внешний запрос по-прежнему выбирает последнюю строку.

## Как объяснить функцию процента

`reserve_change_percent(предыдущее, текущее)` считает `(текущее − предыдущее) × 100 / предыдущее` и округляет до двух десятичных знаков. При базе 11 200 т и текущих 11 300 т функция возвращает **0,89%**. При нулевой базе деление не выполняется и возвращается `NULL`. Модификатор `STRICT` возвращает `NULL` сразу при любом входном `NULL`. [Реализация и тестовые вызовы](../queries/reserve_change_percent.sql)
