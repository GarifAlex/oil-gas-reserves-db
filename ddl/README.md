# Физическая модель PostgreSQL

| Скрипт | Назначение |
|---|---|
| [02_coursework_schema.sql](coursework/02_coursework_schema.sql) | Создаёт 12 таблиц `coursework`, ключи, ограничения и триггеры версий. |
| [03_coursework_dictionary.sql](coursework/03_coursework_dictionary.sql) | Добавляет комментарии к таблицам и полям и проверки непустого текста. |
| [01_schema.sql](legacy-reserves/01_schema.sql) | Создаёт `reserves` для [раннего прототипа](../docs/legacy-reserves.md). |

Установка `coursework`: сначала `02`, затем `03`. Для установки, сделанной до появления словаря, применяется только `03`.
