\set ON_ERROR_STOP on
CREATE ROLE validation_owner LOGIN;
CREATE DATABASE validation_credit OWNER validation_owner
    ENCODING 'UTF8' TEMPLATE template0;
\connect validation_credit
REVOKE ALL ON DATABASE validation_credit FROM PUBLIC;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE, CREATE ON SCHEMA public TO validation_owner;
