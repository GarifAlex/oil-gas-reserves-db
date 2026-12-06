# Физическая модель PostgreSQL

| Скрипт | Назначение |
|---|---|
| [02_coursework_schema.sql](coursework/02_coursework_schema.sql) | Создаёт 12 таблиц `coursework`, ключи, ограничения и триггеры версий. |
| [03_coursework_dictionary.sql](coursework/03_coursework_dictionary.sql) | Добавляет комментарии к таблицам и полям и проверки непустого текста. |
| [04_coursework_release_integrity.sql](coursework/04_coursework_release_integrity.sql) | После малого набора добавляет манифест новых выпусков, сверку полноты и защиту единиц. |
| [05_coursework_indexes.sql](coursework/05_coursework_indexes.sql) | Устанавливает три индекса после базового замера планов в отдельной учебной базе. |
| [01_schema.sql](legacy-reserves/01_schema.sql) | Создаёт `reserves` для [раннего прототипа](../docs/legacy-reserves.md). |

[Полный порядок установки](../README.md#как-запустить-курсовую) включает начальные данные, функцию и сборку витрины.
