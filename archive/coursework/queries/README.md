# SQL-запросы и проверки

| Файл | Назначение |
|---|---|
| [business_questions.sql](business_questions.sql) | Пять бизнес-вопросов и общая подготовка для Q1 и Q2. [Разбор и готовые правки](../docs/queries_explained.md). |
| [reserve_change_percent.sql](reserve_change_percent.sql) | Создаёт функцию PL/pgSQL для процентного изменения и выполняет тестовые вызовы. |
| [benchmark_indexes.sql](benchmark_indexes.sql) | Воспроизводит замеры до и после для B-tree, частичного B-tree, GIN и BRIN в схеме `demo_idx` с откатом. |
| [validate_schema.sql](validate_schema.sql) | Проверяет комментарии, ограничения и защиту утверждённых версий. |
| [validate_project.sql](validate_project.sql) | Проверяет объём данных, полноту выпуска, дату утверждения, единицы, функцию и соответствие витрины рабочей схеме. |

Пробные изменения в проверках откатываются.
