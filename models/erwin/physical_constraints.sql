-- PostgreSQL-specific types, business checks and access paths for chapter 6.
ALTER TABLE natural_person
    ALTER COLUMN passport_series TYPE varchar(4),
    ALTER COLUMN passport_number TYPE varchar(6),
    ADD CONSTRAINT ck_natural_person_passport CHECK (
        passport_series ~ '^[0-9]{4}$' AND passport_number ~ '^[0-9]{6}$');

ALTER TABLE legal_entity
    ALTER COLUMN tin TYPE varchar(10),
    ALTER COLUMN ogrn TYPE varchar(13),
    ADD CONSTRAINT ck_legal_entity_identifiers CHECK (
        tin ~ '^[0-9]{10}$' AND ogrn ~ '^[0-9]{13}$');

ALTER TABLE participation
    ALTER COLUMN ownership_share TYPE numeric(7,4),
    ADD CONSTRAINT ck_participation_share CHECK (ownership_share BETWEEN 0 AND 100);

ALTER TABLE ownership
    ALTER COLUMN share TYPE numeric(7,4),
    ADD CONSTRAINT ck_ownership_share CHECK (share > 0 AND share <= 100),
    ADD CONSTRAINT ck_ownership_distinct_entities CHECK (owner_id <> owned_entity_id);

ALTER TABLE financial_statement
    ADD CONSTRAINT ck_financial_statement_period CHECK (period_start <= period_end);

ALTER TABLE indicator
    ALTER COLUMN value TYPE numeric(20,4),
    ADD CONSTRAINT ck_indicator_period CHECK (period_start <= period_end);

ALTER TABLE credit_terms
    ALTER COLUMN amount_limit TYPE numeric(18,2),
    ADD CONSTRAINT ck_credit_terms_limits CHECK (amount_limit > 0 AND term_limit_months > 0);

ALTER TABLE application
    ALTER COLUMN amount TYPE numeric(18,2),
    ADD CONSTRAINT ck_application_terms CHECK (amount > 0 AND term_months > 0);

ALTER TABLE indicator_assessment
    ALTER COLUMN weight TYPE numeric(7,4),
    ALTER COLUMN threshold TYPE numeric(20,4),
    ADD CONSTRAINT ck_indicator_assessment_weight CHECK (weight BETWEEN 0 AND 1);

ALTER TABLE corporate_approval
    ALTER COLUMN approved_amount TYPE numeric(18,2),
    ADD CONSTRAINT ck_corporate_approval_amount CHECK (approved_amount > 0);

ALTER TABLE collateral
    ALTER COLUMN appraised_value TYPE numeric(18,2),
    ADD CONSTRAINT ck_collateral_amount CHECK (appraised_value > 0);

ALTER TABLE conclusion
    ADD CONSTRAINT ck_conclusion_refusal_reason CHECK (
        (result = 'refused' AND NULLIF(btrim(refusal_reason), '') IS NOT NULL)
        OR (result <> 'refused' AND refusal_reason IS NULL));

ALTER TABLE check_document ADD CONSTRAINT uq_check_document_storage_key UNIQUE (storage_key);
ALTER TABLE currency ADD CONSTRAINT ck_currency_format CHECK (code ~ '^[A-Z]{3}$');

CREATE INDEX ix_application_date ON application (application_date);
CREATE INDEX ix_application_status_date ON application (status, application_date);
CREATE INDEX ix_application_legal_entity ON application (legal_entity_id);
CREATE INDEX ix_participation_legal_entity ON participation (legal_entity_id);
CREATE INDEX ix_ownership_owner ON ownership (owner_id);
CREATE INDEX ix_mandatory_check_application ON mandatory_check (application_id);
CREATE INDEX ix_indicator_assessment_application ON indicator_assessment (application_id);
CREATE INDEX ix_conclusion_application ON conclusion (application_id);
CREATE INDEX ix_check_document_check ON check_document (mandatory_check_id);
CREATE INDEX ix_interim_result_check ON interim_result (mandatory_check_id);
