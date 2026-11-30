# Ранняя учебная модель reserves

`reserves` хранит оценки запасов по залежам, помесячную добычу и историю операторов. У этой модели свой набор бизнес-вопросов, свой генератор и своя витрина. Актуальная курсовая с подсчётными объектами и версиями выпусков описана в [основном README](../README.md).

[Предметная область ранней модели](domain.md) · [11 сущностей](model.md) · [ER-диаграмма](../diagrams/legacy-reserves/er-diagram.md) · [Разбор конспекта коллег](colleagues_materials_analysis.md)

## Воспроизведение раннего прототипа

Для отдельного запуска создайте пустую учебную базу. Команды установки рассчитаны на чистую схему.

```bash
createdb oil_gas_reserves_legacy
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves_legacy -f ddl/legacy-reserves/01_schema.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves_legacy -f data/legacy-reserves/01_seed.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves_legacy -f queries/legacy-reserves/02_function.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves_legacy -f queries/legacy-reserves/01_business_questions.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves_legacy -f mart/legacy-reserves/01_mart.sql
psql -v ON_ERROR_STOP=1 -d oil_gas_reserves_legacy -f queries/legacy-reserves/04_validation.sql
```

Малый набор даёт 576 строк запасов и 3 456 строк месячной добычи. Для большого набора запустите [генератор](../data/legacy-reserves/02_large_dataset.sql) после малого наполнения и перед установкой витрины. В проверенном большом наборе 23 808 строк запасов и 238 080 строк добычи.

Проверки `queries/legacy-reserves/04_validation.sql` используют таблицы витрины и приводят ожидаемые числа для малого набора. [Бенчмарк индексов](../queries/legacy-reserves/03_explain_benchmark.sql) временно меняет индекс в транзакции. Его следует выполнять в отдельной учебной базе.
