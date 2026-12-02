-- Provide the continuous daily date spine required by the semantic models.
select date_day::date as date_day
-- The date-series bounds are inclusive, yielding one row per calendar day.
from generate_series(
    date '2000-01-01',
    date '2050-12-31',
    interval '1 day'
) as dates(date_day)
