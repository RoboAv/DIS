\set ON_ERROR_STOP on
BEGIN;
\ir logical_schema.sql
\ir physical_constraints.sql
COMMIT;
