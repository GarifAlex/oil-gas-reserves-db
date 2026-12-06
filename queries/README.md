# Запросы и проверки PostgreSQL

| Скрипт | Назначение |
|---|---|
| [05_coursework_business_questions.sql](coursework/05_coursework_business_questions.sql) | Пять вопросов курсовой по `coursework`. Можно менять даты и коды в запросах. |
| [06_coursework_validation.sql](coursework/06_coursework_validation.sql) | Проверки словаря, ограничений и утверждения на учебном наборе. Пробные записи откатываются. |
| [07_reserve_normalization.sql](coursework/07_reserve_normalization.sql) | Практикум по нормализации. Создаёт сырую ведомость в `source` и показывает 1НФ, 2НФ и 3НФ в `nf_lesson`. |
| [08_reserve_change_percent.sql](coursework/08_reserve_change_percent.sql) | PL/pgSQL для процентного изменения с тестовыми вызовами. |
| [09_coursework_benchmark.sql](coursework/09_coursework_benchmark.sql) | Одинаковые запросы для замеров до и после добавления индексов курсовой. |
| [10_coursework_acceptance.sql](coursework/10_coursework_acceptance.sql) | Проверки неполного выпуска, единиц, объёма данных и сверка всей витрины. Пробные записи откатываются. |
| [01_business_questions.sql](legacy-reserves/01_business_questions.sql) | Пять вопросов ранней модели `reserves`. |
| [02_function.sql](legacy-reserves/02_function.sql) | Выработанность по данным `reserves` и примеры вызова. |
| [03_explain_benchmark.sql](legacy-reserves/03_explain_benchmark.sql) | План запросов `reserves` с индексом и без него. Запускается в отдельной учебной базе. |
| [04_validation.sql](legacy-reserves/04_validation.sql) | Проверки малого набора `reserves` после установки `mart`. |
