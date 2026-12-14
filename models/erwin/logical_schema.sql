-- PostgreSQL dialect for erwin Data Modeler reverse engineering.
-- Retention policies are settings outside the entity model.
CREATE TYPE legal_entity_status AS ENUM ('active', 'reorganizing', 'liquidating', 'terminated');
CREATE TYPE participation_role AS ENUM ('founder', 'director', 'beneficiary', 'representative');
CREATE TYPE consent_status AS ENUM ('active', 'revoked', 'expired');
CREATE TYPE check_result AS ENUM ('passed', 'failed');
CREATE TYPE assessment_outcome AS ENUM ('strengthens', 'weakens', 'blocks');
CREATE TYPE application_status AS ENUM ('draft', 'under_review', 'completed', 'refused', 'cancelled', 'expired');
CREATE TYPE deal_type AS ENUM ('major', 'interested_party');
CREATE TYPE conclusion_result AS ENUM ('approved', 'approved_with_conditions', 'refused');
CREATE TYPE risk_level AS ENUM ('low', 'medium', 'high', 'critical');
-- retention_category setting values: client, indicator, package, terms.
CREATE TYPE user_role AS ENUM ('legal_entity_representative', 'client_manager', 'credit_analyst', 'underwriter', 'financial_monitoring_specialist', 'retention_admin', 'manager', 'system_admin');
CREATE TYPE account_status AS ENUM ('active', 'blocked');

CREATE TABLE natural_person (
    id bigint PRIMARY KEY,
    last_name text NOT NULL,
    first_name text NOT NULL,
    patronymic text,
    passport_series text NOT NULL,
    passport_number text NOT NULL,
    birth_date date NOT NULL,
    citizenship text NOT NULL,
    address text NOT NULL
);

CREATE TABLE legal_entity (
    id bigint PRIMARY KEY,
    name text NOT NULL,
    legal_form text NOT NULL,
    tin text NOT NULL UNIQUE,
    ogrn text NOT NULL UNIQUE,
    okved_code text NOT NULL,
    status legal_entity_status NOT NULL,
    address text NOT NULL,
    licence text
);

CREATE TABLE participation (
    id bigint PRIMARY KEY,
    person_id bigint NOT NULL,
    legal_entity_id bigint NOT NULL,
    role participation_role NOT NULL,
    ownership_share numeric,
    basis text NOT NULL
);

CREATE TABLE ownership (
    id bigint PRIMARY KEY,
    owner_id bigint NOT NULL,
    owned_entity_id bigint NOT NULL,
    share numeric NOT NULL,
    basis text NOT NULL
);

CREATE TABLE consent (
    id bigint PRIMARY KEY,
    person_id bigint,
    legal_entity_id bigint,
    processing_purpose text NOT NULL,
    basis text NOT NULL,
    valid_until date NOT NULL,
    status consent_status NOT NULL,
    CONSTRAINT ck_consent_grantor CHECK ((person_id IS NULL) <> (legal_entity_id IS NULL))
);

CREATE TABLE financial_statement (
    id bigint PRIMARY KEY,
    legal_entity_id bigint NOT NULL,
    form text NOT NULL,
    period_start date NOT NULL,
    period_end date NOT NULL,
    currency_code text NOT NULL,
    prepared_on date NOT NULL
);

CREATE TABLE indicator (
    id bigint PRIMARY KEY,
    financial_statement_id bigint,
    kind text NOT NULL,
    period_start date NOT NULL,
    period_end date NOT NULL,
    value numeric NOT NULL,
    source text NOT NULL,
    recorded_on date NOT NULL
);

CREATE TABLE application (
    id bigint PRIMARY KEY,
    legal_entity_id bigint NOT NULL,
    credit_terms_id bigint NOT NULL,
    number text NOT NULL UNIQUE,
    application_date date NOT NULL,
    channel_code text NOT NULL,
    amount numeric NOT NULL,
    term_months integer NOT NULL,
    status application_status NOT NULL,
    purpose_code text NOT NULL
);

CREATE TABLE credit_terms (
    id bigint PRIMARY KEY,
    product text NOT NULL,
    currency_code text NOT NULL,
    amount_limit numeric NOT NULL,
    term_limit_months integer NOT NULL,
    collateral_required boolean NOT NULL
);

CREATE TABLE indicator_assessment (
    id bigint PRIMARY KEY,
    indicator_id bigint NOT NULL,
    application_id bigint NOT NULL,
    weight numeric NOT NULL,
    threshold numeric NOT NULL,
    outcome assessment_outcome NOT NULL
);

CREATE TABLE corporate_approval (
    id bigint PRIMARY KEY,
    application_id bigint NOT NULL,
    decision_body text NOT NULL,
    decision_on date NOT NULL,
    deal_type deal_type NOT NULL,
    approved_amount numeric NOT NULL
);

CREATE TABLE collateral (
    id bigint PRIMARY KEY,
    application_id bigint NOT NULL,
    kind text NOT NULL,
    pledged_asset text NOT NULL,
    appraised_value numeric NOT NULL,
    encumbrance text
);

CREATE TABLE conclusion (
    id bigint PRIMARY KEY,
    application_id bigint NOT NULL,
    result conclusion_result NOT NULL,
    risk_level risk_level NOT NULL,
    valid_until date NOT NULL,
    refusal_reason text
);

CREATE TABLE mandatory_check (
    id bigint PRIMARY KEY,
    application_id bigint NOT NULL,
    consent_id bigint,
    participation_id bigint,
    type_code text NOT NULL,
    rule text NOT NULL,
    result check_result NOT NULL,
    source text NOT NULL,
    checked_on date NOT NULL
);

CREATE TABLE check_document (
    id bigint PRIMARY KEY,
    mandatory_check_id bigint NOT NULL,
    file_name text NOT NULL,
    storage_key text NOT NULL,
    document_type text NOT NULL,
    document_date date NOT NULL
);

CREATE TABLE interim_result (
    id bigint PRIMARY KEY,
    mandatory_check_id bigint NOT NULL,
    author_id bigint NOT NULL,
    result_text text NOT NULL,
    recorded_on date NOT NULL
);

CREATE TABLE application_channel (
    code text PRIMARY KEY,
    name text NOT NULL
);

CREATE TABLE assessment_purpose (
    code text PRIMARY KEY,
    name text NOT NULL
);

CREATE TABLE check_type (
    code text PRIMARY KEY,
    name text NOT NULL
);

CREATE TABLE currency (
    code text PRIMARY KEY,
    name text NOT NULL
);

CREATE TABLE user_account (
    id bigint PRIMARY KEY,
    login text NOT NULL UNIQUE,
    password_hash text NOT NULL,
    role user_role NOT NULL,
    status account_status NOT NULL
);

ALTER TABLE participation
    ADD CONSTRAINT fk_participation_person_id FOREIGN KEY (person_id) REFERENCES natural_person (id),
    ADD CONSTRAINT fk_participation_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES legal_entity (id);

ALTER TABLE ownership
    ADD CONSTRAINT fk_ownership_owner_id FOREIGN KEY (owner_id) REFERENCES legal_entity (id),
    ADD CONSTRAINT fk_ownership_owned_entity_id FOREIGN KEY (owned_entity_id) REFERENCES legal_entity (id);

ALTER TABLE consent
    ADD CONSTRAINT fk_consent_person_id FOREIGN KEY (person_id) REFERENCES natural_person (id),
    ADD CONSTRAINT fk_consent_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES legal_entity (id);

ALTER TABLE financial_statement
    ADD CONSTRAINT fk_financial_statement_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES legal_entity (id),
    ADD CONSTRAINT fk_financial_statement_currency_code FOREIGN KEY (currency_code) REFERENCES currency (code);

ALTER TABLE indicator
    ADD CONSTRAINT fk_indicator_financial_statement_id FOREIGN KEY (financial_statement_id) REFERENCES financial_statement (id);

ALTER TABLE application
    ADD CONSTRAINT fk_application_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES legal_entity (id),
    ADD CONSTRAINT fk_application_credit_terms_id FOREIGN KEY (credit_terms_id) REFERENCES credit_terms (id),
    ADD CONSTRAINT fk_application_channel_code FOREIGN KEY (channel_code) REFERENCES application_channel (code),
    ADD CONSTRAINT fk_application_purpose_code FOREIGN KEY (purpose_code) REFERENCES assessment_purpose (code);

ALTER TABLE credit_terms
    ADD CONSTRAINT fk_credit_terms_currency_code FOREIGN KEY (currency_code) REFERENCES currency (code);

ALTER TABLE mandatory_check
    ADD CONSTRAINT fk_mandatory_check_application_id FOREIGN KEY (application_id) REFERENCES application (id),
    ADD CONSTRAINT fk_mandatory_check_consent_id FOREIGN KEY (consent_id) REFERENCES consent (id),
    ADD CONSTRAINT fk_mandatory_check_participation_id FOREIGN KEY (participation_id) REFERENCES participation (id),
    ADD CONSTRAINT fk_mandatory_check_type_code FOREIGN KEY (type_code) REFERENCES check_type (code);

ALTER TABLE check_document
    ADD CONSTRAINT fk_check_document_mandatory_check_id FOREIGN KEY (mandatory_check_id) REFERENCES mandatory_check (id);

ALTER TABLE interim_result
    ADD CONSTRAINT fk_interim_result_mandatory_check_id FOREIGN KEY (mandatory_check_id) REFERENCES mandatory_check (id),
    ADD CONSTRAINT fk_interim_result_author_id FOREIGN KEY (author_id) REFERENCES user_account (id);

ALTER TABLE indicator_assessment
    ADD CONSTRAINT fk_indicator_assessment_indicator_id FOREIGN KEY (indicator_id) REFERENCES indicator (id),
    ADD CONSTRAINT fk_indicator_assessment_application_id FOREIGN KEY (application_id) REFERENCES application (id);

ALTER TABLE corporate_approval
    ADD CONSTRAINT fk_corporate_approval_application_id FOREIGN KEY (application_id) REFERENCES application (id);

ALTER TABLE collateral
    ADD CONSTRAINT fk_collateral_application_id FOREIGN KEY (application_id) REFERENCES application (id);

ALTER TABLE conclusion
    ADD CONSTRAINT fk_conclusion_application_id FOREIGN KEY (application_id) REFERENCES application (id);
