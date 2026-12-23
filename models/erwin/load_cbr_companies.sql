-- Run in psql from models/erwin. Use \set save_companies on to keep the snapshot.
\set ON_ERROR_STOP on
\if :{?save_companies}
\else
  \set save_companies off
\endif
BEGIN;
CREATE TEMP TABLE companies (
    name text NOT NULL CHECK (btrim(name) <> ''),
    ogrn text PRIMARY KEY CHECK (ogrn ~ '^[0-9]{13}$'),
    reg_number text NOT NULL,
    licence_status text NOT NULL,
    as_of date NOT NULL
) ON COMMIT DROP;
\copy companies FROM 'cbr_companies_active.csv' WITH (FORMAT csv, HEADER, DELIMITER ';', ENCODING 'UTF8')

DO $$
BEGIN
    IF (SELECT count(DISTINCT as_of) FROM companies) <> 1
       OR EXISTS (SELECT FROM companies WHERE licence_status <> 'Действующая') THEN
        RAISE EXCEPTION 'Invalid CBR snapshot';
    END IF;
END $$;

SELECT c.as_of, count(*) AS companies, count(e.id) AS matched
FROM companies c LEFT JOIN public.legal_entity e USING (ogrn)
GROUP BY c.as_of;
SELECT name, ogrn FROM companies ORDER BY ogrn LIMIT 5;

\if :save_companies
  CREATE SCHEMA IF NOT EXISTS etl;
  CREATE TABLE IF NOT EXISTS etl.cbr_company (
      name text NOT NULL, ogrn text NOT NULL, reg_number text NOT NULL,
      licence_status text NOT NULL, as_of date NOT NULL,
      PRIMARY KEY (as_of, ogrn)
  );
  INSERT INTO etl.cbr_company (name, ogrn, reg_number, licence_status, as_of)
  SELECT name, ogrn, reg_number, licence_status, as_of FROM companies
  ON CONFLICT (as_of, ogrn) DO UPDATE SET
      name = excluded.name, reg_number = excluded.reg_number,
      licence_status = excluded.licence_status;
  COMMIT;
\else
  ROLLBACK;
\endif
