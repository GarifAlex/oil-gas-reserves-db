# Архив курсовой работы

В [coursework/](coursework/README.md) сохранена прежняя версия проекта. В ней оценка относилась к версии выпуска, а каждый показатель запасов записывался в отдельную строку. Нефть и конденсат учитывались в тоннах, газ — в тысячах кубических метров.

В [актуальной версии](../README.md) используется схема `reserves`. У неё другие ключи и единицы измерения. В архиве сохранены исходные пути между файлами, поэтому старые описания и команды относятся к каталогу `archive/coursework/`. Корневой `compose.yaml` использует только файлы актуальной модели.

| Материалы прежнего проекта | Актуальные материалы |
|---|---|
| [Описание и границы](coursework/docs/coursework.md) | [Предметная область](../docs/01_domain.md) и [сущности](../docs/02_entities.md) |
| [Диаграммы](coursework/diagrams/data_model.md) | [КМД, ЛМД и ФМД](../docs/03_models.md) |
| [Нормализация](coursework/docs/normalization.md) | [Разложение ведомости до 3НФ](../docs/04_normalization.md) |
| [Старая схема](coursework/ddl/schema.sql) и [загрузка](coursework/data/README.md) | [Схема reserves](../ddl/01_schema.sql) и [справочники](../data/01_reference.sql) |
| [Запросы](coursework/queries/README.md) и [витрина](coursework/mart/README.md) | [План аналитических запросов](../queries/README.md) и [требования к витрине](../mart/README.md) |

[Отчёт](coursework/docs/coursework_report.md) и [презентация](coursework/docs/coursework_defense.pptx) описывают прежнюю модель. Архив содержит файлы проекта. Резервная копия базы данных в репозиторий не включена.
