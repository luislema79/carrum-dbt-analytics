select date_day::date as date_day
from generate_series(
    date '2000-01-01',
    date '2050-12-31',
    interval '1 day'
) as dates(date_day)
