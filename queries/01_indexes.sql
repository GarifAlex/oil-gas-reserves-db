-- Пункт 7. Установка после загрузки данных. Повторный запуск сохраняет индексы.

-- Вопрос 2. Для расчёта среднего нужны объекты того же месторождения.
CREATE INDEX IF NOT EXISTS calc_object_field_idx
    ON reserves.calc_object USING btree (field_id);

-- Вопрос 2. В выборке заранее известны сырьё, категория и дата.
-- Уникальный ключ reserve_line_grain начинается с объекта, который ещё не выбран.
CREATE INDEX IF NOT EXISTS reserve_line_type_category_date_idx
    ON reserves.reserve_line USING btree (resource_type_id, category_id, as_of_date);

-- Вопрос 1. Генератор записывает оценки по возрастанию даты.
-- На небольшой таблице берём по две страницы на диапазон BRIN.
CREATE INDEX IF NOT EXISTS reserve_line_date_brin_idx
    ON reserves.reserve_line USING brin (as_of_date) WITH (pages_per_range = 2);
