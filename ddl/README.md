# Схема PostgreSQL

| Файл | Назначение |
|---|---|
| [schema.sql](schema.sql) | Создаёт 12 предметных таблиц `coursework`, ключи и триггеры версий. |
| [data_dictionary.sql](data_dictionary.sql) | Добавляет комментарии к таблицам и полям и проверки непустого текста. |
| [approval_date.sql](approval_date.sql) | Проверяет, что утверждение оценки приходится на дату состояния запасов или позже. |
| [release_integrity.sql](release_integrity.sql) | После малого набора добавляет перечень ожидаемых позиций, проверку полноты выпусков и защиту единиц. |
| [analytics_indexes.sql](analytics_indexes.sql) | Устанавливает три рабочих индекса для аналитических запросов. |
| [normalization_demo.sql](normalization_demo.sql) | Показывает декомпозицию и аномалии вставки, изменения и удаления в схеме `demo_norm`. |

[Порядок установки](../README.md#как-запустить-курсовую)
