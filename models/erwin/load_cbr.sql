-- Run in psql from models/erwin. Set save_rates to on to persist the import.
\set ON_ERROR_STOP on
\if :{?save_rates}
\else
  \set save_rates off
\endif
BEGIN;
CREATE TEMP TABLE feed (body xml NOT NULL) ON COMMIT DROP;
\copy feed FROM 'cbr_20260122.xml' WITH (ENCODING 'WIN1251')

CREATE TEMP TABLE rates (
    code text PRIMARY KEY, name text NOT NULL,
    rate numeric NOT NULL CHECK (rate > 0),
    day date NOT NULL CHECK (day = DATE '2026-01-22')
) ON COMMIT DROP;
INSERT INTO rates
SELECT code, name, replace(price, ',', '.')::numeric / units,
       to_date(dt, 'DD.MM.YYYY')
FROM feed, XMLTABLE('/ValCurs/Valute' PASSING body COLUMNS
    code text PATH 'CharCode', name text PATH 'Name',
    price text PATH 'Value', units integer PATH 'Nominal',
    dt text PATH '../@Date');

DO $$
BEGIN
    IF (SELECT count(*) FROM rates) <> 54 THEN
        RAISE EXCEPTION 'Incomplete CBR data for 2026-01-22';
    END IF;
END $$;

INSERT INTO public.currency (code, name)
SELECT code, name FROM rates
ON CONFLICT (code) DO NOTHING;

LOCK TABLE public.indicator IN SHARE ROW EXCLUSIVE MODE;
INSERT INTO public.indicator
    (id, kind, period_start, period_end, value, source, recorded_on)
SELECT (SELECT coalesce(max(id), 0) FROM public.indicator)
       + row_number() OVER (ORDER BY code),
       code || '/RUB', day, day, rate,
       'https://www.cbr.ru/scripts/XML_daily.asp?date_req=22/01/2026',
       CURRENT_DATE
FROM rates r
WHERE NOT EXISTS (
    SELECT 1 FROM public.indicator i
    WHERE i.kind = r.code || '/RUB' AND i.period_start = r.day
      AND i.period_end = r.day
      AND i.source = 'https://www.cbr.ru/scripts/XML_daily.asp?date_req=22/01/2026'
);

SELECT a.number, a.amount, t.currency_code, i.value AS rub_rate,
       round(a.amount * i.value, 2) AS amount_rub
FROM public.application a
JOIN public.credit_terms t ON t.id = a.credit_terms_id
JOIN public.indicator i ON i.kind = t.currency_code || '/RUB'
    AND i.period_start = a.application_date
    AND i.source = 'https://www.cbr.ru/scripts/XML_daily.asp?date_req=22/01/2026'
WHERE a.id = 21;
\if :save_rates
  COMMIT;
\else
  ROLLBACK;
\endif
