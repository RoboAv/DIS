-- Физическая схема PostgreSQL, экспорт из учебной базы.

CREATE TYPE public.account_status AS ENUM (
    'active',
    'blocked'
);

CREATE TYPE public.application_status AS ENUM (
    'draft',
    'under_review',
    'completed',
    'refused',
    'cancelled',
    'expired'
);

CREATE TYPE public.assessment_outcome AS ENUM (
    'strengthens',
    'weakens',
    'blocks'
);

CREATE TYPE public.check_result AS ENUM (
    'passed',
    'failed'
);

CREATE TYPE public.conclusion_result AS ENUM (
    'approved',
    'approved_with_conditions',
    'refused'
);

CREATE TYPE public.consent_status AS ENUM (
    'active',
    'revoked',
    'expired'
);

CREATE TYPE public.deal_type AS ENUM (
    'major',
    'interested_party'
);

CREATE TYPE public.legal_entity_status AS ENUM (
    'active',
    'reorganizing',
    'liquidating',
    'terminated'
);

CREATE TYPE public.participation_role AS ENUM (
    'founder',
    'director',
    'beneficiary',
    'representative'
);

CREATE TYPE public.risk_level AS ENUM (
    'low',
    'medium',
    'high',
    'critical'
);

CREATE TYPE public.user_role AS ENUM (
    'legal_entity_representative',
    'client_manager',
    'credit_analyst',
    'underwriter',
    'financial_monitoring_specialist',
    'retention_admin',
    'manager',
    'system_admin'
);

CREATE TABLE public.application (
    id bigint NOT NULL,
    legal_entity_id bigint NOT NULL,
    credit_terms_id bigint NOT NULL,
    number text NOT NULL,
    application_date date NOT NULL,
    channel_code text NOT NULL,
    amount numeric(18,2) NOT NULL,
    term_months integer NOT NULL,
    status public.application_status NOT NULL,
    purpose_code text NOT NULL,
    CONSTRAINT ck_application_terms CHECK (((amount > (0)::numeric) AND (term_months > 0)))
);

CREATE TABLE public.application_channel (
    code text CONSTRAINT application_channel_code_not_null1 NOT NULL,
    name text NOT NULL
);

CREATE TABLE public.assessment_purpose (
    code text NOT NULL,
    name text NOT NULL
);

CREATE TABLE public.check_document (
    id bigint NOT NULL,
    mandatory_check_id bigint NOT NULL,
    file_name text NOT NULL,
    storage_key text NOT NULL,
    document_type text NOT NULL,
    document_date date NOT NULL
);

CREATE TABLE public.check_type (
    code text NOT NULL,
    name text NOT NULL
);

CREATE TABLE public.collateral (
    id bigint NOT NULL,
    application_id bigint NOT NULL,
    kind text NOT NULL,
    pledged_asset text NOT NULL,
    appraised_value numeric(18,2) NOT NULL,
    encumbrance text,
    CONSTRAINT ck_collateral_amount CHECK ((appraised_value > (0)::numeric))
);

CREATE TABLE public.conclusion (
    id bigint NOT NULL,
    application_id bigint NOT NULL,
    result public.conclusion_result NOT NULL,
    risk_level public.risk_level NOT NULL,
    valid_until date NOT NULL,
    refusal_reason text,
    CONSTRAINT ck_conclusion_refusal_reason CHECK ((((result = 'refused'::public.conclusion_result) AND (NULLIF(btrim(refusal_reason), ''::text) IS NOT NULL)) OR ((result <> 'refused'::public.conclusion_result) AND (refusal_reason IS NULL))))
);

CREATE TABLE public.consent (
    id bigint NOT NULL,
    person_id bigint,
    legal_entity_id bigint,
    processing_purpose text NOT NULL,
    basis text NOT NULL,
    valid_until date NOT NULL,
    status public.consent_status NOT NULL,
    CONSTRAINT ck_consent_grantor CHECK (((person_id IS NULL) <> (legal_entity_id IS NULL)))
);

CREATE TABLE public.corporate_approval (
    id bigint NOT NULL,
    application_id bigint NOT NULL,
    decision_body text NOT NULL,
    decision_on date NOT NULL,
    deal_type public.deal_type NOT NULL,
    approved_amount numeric(18,2) NOT NULL,
    CONSTRAINT ck_corporate_approval_amount CHECK ((approved_amount > (0)::numeric))
);

CREATE TABLE public.credit_terms (
    id bigint NOT NULL,
    product text NOT NULL,
    currency_code text NOT NULL,
    amount_limit numeric(18,2) NOT NULL,
    term_limit_months integer NOT NULL,
    collateral_required boolean NOT NULL,
    CONSTRAINT ck_credit_terms_limits CHECK (((amount_limit > (0)::numeric) AND (term_limit_months > 0)))
);

CREATE TABLE public.currency (
    code text NOT NULL,
    name text NOT NULL,
    CONSTRAINT ck_currency_format CHECK ((code ~ '^[A-Z]{3}$'::text))
);

CREATE TABLE public.financial_statement (
    id bigint NOT NULL,
    legal_entity_id bigint NOT NULL,
    form text NOT NULL,
    period_start date NOT NULL,
    period_end date NOT NULL,
    currency_code text NOT NULL,
    prepared_on date NOT NULL,
    CONSTRAINT ck_financial_statement_period CHECK ((period_start <= period_end))
);

CREATE TABLE public.indicator (
    id bigint NOT NULL,
    financial_statement_id bigint,
    kind text NOT NULL,
    period_start date NOT NULL,
    period_end date NOT NULL,
    value numeric(20,4) NOT NULL,
    source text NOT NULL,
    recorded_on date NOT NULL,
    CONSTRAINT ck_indicator_period CHECK ((period_start <= period_end))
);

CREATE TABLE public.indicator_assessment (
    id bigint NOT NULL,
    indicator_id bigint NOT NULL,
    application_id bigint NOT NULL,
    weight numeric(7,4) NOT NULL,
    threshold numeric(20,4) NOT NULL,
    outcome public.assessment_outcome NOT NULL,
    CONSTRAINT ck_indicator_assessment_weight CHECK (((weight >= (0)::numeric) AND (weight <= (1)::numeric)))
);

CREATE TABLE public.interim_result (
    id bigint NOT NULL,
    mandatory_check_id bigint NOT NULL,
    author_id bigint NOT NULL,
    result_text text NOT NULL,
    recorded_on date NOT NULL
);

CREATE TABLE public.legal_entity (
    id bigint NOT NULL,
    name text NOT NULL,
    legal_form text NOT NULL,
    tin character varying(10) NOT NULL,
    ogrn character varying(13) NOT NULL,
    okved_code text NOT NULL,
    status public.legal_entity_status NOT NULL,
    address text NOT NULL,
    licence text,
    CONSTRAINT ck_legal_entity_identifiers CHECK ((((tin)::text ~ '^[0-9]{10}$'::text) AND ((ogrn)::text ~ '^[0-9]{13}$'::text)))
);

CREATE TABLE public.mandatory_check (
    id bigint NOT NULL,
    application_id bigint NOT NULL,
    consent_id bigint,
    participation_id bigint,
    type_code text NOT NULL,
    rule text NOT NULL,
    result public.check_result NOT NULL,
    source text NOT NULL,
    checked_on date NOT NULL
);

CREATE TABLE public.natural_person (
    id bigint NOT NULL,
    last_name text NOT NULL,
    first_name text NOT NULL,
    patronymic text,
    passport_series character varying(4) NOT NULL,
    passport_number character varying(6) NOT NULL,
    birth_date date NOT NULL,
    citizenship text NOT NULL,
    address text NOT NULL,
    CONSTRAINT ck_natural_person_passport CHECK ((((passport_series)::text ~ '^[0-9]{4}$'::text) AND ((passport_number)::text ~ '^[0-9]{6}$'::text)))
);

CREATE TABLE public.ownership (
    id bigint NOT NULL,
    owner_id bigint NOT NULL,
    owned_entity_id bigint NOT NULL,
    share numeric(7,4) NOT NULL,
    basis text NOT NULL,
    CONSTRAINT ck_ownership_distinct_entities CHECK ((owner_id <> owned_entity_id)),
    CONSTRAINT ck_ownership_share CHECK (((share > (0)::numeric) AND (share <= (100)::numeric)))
);

CREATE TABLE public.participation (
    id bigint NOT NULL,
    person_id bigint NOT NULL,
    legal_entity_id bigint NOT NULL,
    role public.participation_role NOT NULL,
    ownership_share numeric(7,4),
    basis text NOT NULL,
    CONSTRAINT ck_participation_share CHECK (((ownership_share >= (0)::numeric) AND (ownership_share <= (100)::numeric)))
);

CREATE TABLE public.user_account (
    id bigint NOT NULL,
    login text NOT NULL,
    password_hash text NOT NULL,
    role public.user_role NOT NULL,
    status public.account_status NOT NULL
);

ALTER TABLE ONLY public.application_channel
    ADD CONSTRAINT application_channel_pkey PRIMARY KEY (code);

ALTER TABLE ONLY public.application
    ADD CONSTRAINT application_number_key UNIQUE (number);

ALTER TABLE ONLY public.application
    ADD CONSTRAINT application_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.assessment_purpose
    ADD CONSTRAINT assessment_purpose_pkey PRIMARY KEY (code);

ALTER TABLE ONLY public.check_document
    ADD CONSTRAINT check_document_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.check_type
    ADD CONSTRAINT check_type_pkey PRIMARY KEY (code);

ALTER TABLE ONLY public.collateral
    ADD CONSTRAINT collateral_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.conclusion
    ADD CONSTRAINT conclusion_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.consent
    ADD CONSTRAINT consent_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.corporate_approval
    ADD CONSTRAINT corporate_approval_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.credit_terms
    ADD CONSTRAINT credit_terms_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.currency
    ADD CONSTRAINT currency_pkey PRIMARY KEY (code);

ALTER TABLE ONLY public.financial_statement
    ADD CONSTRAINT financial_statement_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.indicator_assessment
    ADD CONSTRAINT indicator_assessment_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.indicator
    ADD CONSTRAINT indicator_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.interim_result
    ADD CONSTRAINT interim_result_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.legal_entity
    ADD CONSTRAINT legal_entity_ogrn_key UNIQUE (ogrn);

ALTER TABLE ONLY public.legal_entity
    ADD CONSTRAINT legal_entity_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.legal_entity
    ADD CONSTRAINT legal_entity_tin_key UNIQUE (tin);

ALTER TABLE ONLY public.mandatory_check
    ADD CONSTRAINT mandatory_check_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.natural_person
    ADD CONSTRAINT natural_person_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.ownership
    ADD CONSTRAINT ownership_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.participation
    ADD CONSTRAINT participation_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.check_document
    ADD CONSTRAINT uq_check_document_storage_key UNIQUE (storage_key);

ALTER TABLE ONLY public.user_account
    ADD CONSTRAINT user_account_login_key UNIQUE (login);

ALTER TABLE ONLY public.user_account
    ADD CONSTRAINT user_account_pkey PRIMARY KEY (id);

CREATE INDEX ix_application_date ON public.application USING btree (application_date);

CREATE INDEX ix_application_legal_entity ON public.application USING btree (legal_entity_id);

CREATE INDEX ix_application_status_date ON public.application USING btree (status, application_date);

CREATE INDEX ix_check_document_check ON public.check_document USING btree (mandatory_check_id);

CREATE INDEX ix_conclusion_application ON public.conclusion USING btree (application_id);

CREATE INDEX ix_indicator_assessment_application ON public.indicator_assessment USING btree (application_id);

CREATE INDEX ix_interim_result_check ON public.interim_result USING btree (mandatory_check_id);

CREATE INDEX ix_mandatory_check_application ON public.mandatory_check USING btree (application_id);

CREATE INDEX ix_ownership_owner ON public.ownership USING btree (owner_id);

CREATE INDEX ix_participation_legal_entity ON public.participation USING btree (legal_entity_id);

ALTER TABLE ONLY public.application
    ADD CONSTRAINT fk_application_channel_code FOREIGN KEY (channel_code) REFERENCES public.application_channel(code);

ALTER TABLE ONLY public.application
    ADD CONSTRAINT fk_application_credit_terms_id FOREIGN KEY (credit_terms_id) REFERENCES public.credit_terms(id);

ALTER TABLE ONLY public.application
    ADD CONSTRAINT fk_application_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES public.legal_entity(id);

ALTER TABLE ONLY public.application
    ADD CONSTRAINT fk_application_purpose_code FOREIGN KEY (purpose_code) REFERENCES public.assessment_purpose(code);

ALTER TABLE ONLY public.check_document
    ADD CONSTRAINT fk_check_document_mandatory_check_id FOREIGN KEY (mandatory_check_id) REFERENCES public.mandatory_check(id);

ALTER TABLE ONLY public.collateral
    ADD CONSTRAINT fk_collateral_application_id FOREIGN KEY (application_id) REFERENCES public.application(id);

ALTER TABLE ONLY public.conclusion
    ADD CONSTRAINT fk_conclusion_application_id FOREIGN KEY (application_id) REFERENCES public.application(id);

ALTER TABLE ONLY public.consent
    ADD CONSTRAINT fk_consent_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES public.legal_entity(id);

ALTER TABLE ONLY public.consent
    ADD CONSTRAINT fk_consent_person_id FOREIGN KEY (person_id) REFERENCES public.natural_person(id);

ALTER TABLE ONLY public.corporate_approval
    ADD CONSTRAINT fk_corporate_approval_application_id FOREIGN KEY (application_id) REFERENCES public.application(id);

ALTER TABLE ONLY public.credit_terms
    ADD CONSTRAINT fk_credit_terms_currency_code FOREIGN KEY (currency_code) REFERENCES public.currency(code);

ALTER TABLE ONLY public.financial_statement
    ADD CONSTRAINT fk_financial_statement_currency_code FOREIGN KEY (currency_code) REFERENCES public.currency(code);

ALTER TABLE ONLY public.financial_statement
    ADD CONSTRAINT fk_financial_statement_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES public.legal_entity(id);

ALTER TABLE ONLY public.indicator_assessment
    ADD CONSTRAINT fk_indicator_assessment_application_id FOREIGN KEY (application_id) REFERENCES public.application(id);

ALTER TABLE ONLY public.indicator_assessment
    ADD CONSTRAINT fk_indicator_assessment_indicator_id FOREIGN KEY (indicator_id) REFERENCES public.indicator(id);

ALTER TABLE ONLY public.indicator
    ADD CONSTRAINT fk_indicator_financial_statement_id FOREIGN KEY (financial_statement_id) REFERENCES public.financial_statement(id);

ALTER TABLE ONLY public.interim_result
    ADD CONSTRAINT fk_interim_result_author_id FOREIGN KEY (author_id) REFERENCES public.user_account(id);

ALTER TABLE ONLY public.interim_result
    ADD CONSTRAINT fk_interim_result_mandatory_check_id FOREIGN KEY (mandatory_check_id) REFERENCES public.mandatory_check(id);

ALTER TABLE ONLY public.mandatory_check
    ADD CONSTRAINT fk_mandatory_check_application_id FOREIGN KEY (application_id) REFERENCES public.application(id);

ALTER TABLE ONLY public.mandatory_check
    ADD CONSTRAINT fk_mandatory_check_consent_id FOREIGN KEY (consent_id) REFERENCES public.consent(id);

ALTER TABLE ONLY public.mandatory_check
    ADD CONSTRAINT fk_mandatory_check_participation_id FOREIGN KEY (participation_id) REFERENCES public.participation(id);

ALTER TABLE ONLY public.mandatory_check
    ADD CONSTRAINT fk_mandatory_check_type_code FOREIGN KEY (type_code) REFERENCES public.check_type(code);

ALTER TABLE ONLY public.ownership
    ADD CONSTRAINT fk_ownership_owned_entity_id FOREIGN KEY (owned_entity_id) REFERENCES public.legal_entity(id);

ALTER TABLE ONLY public.ownership
    ADD CONSTRAINT fk_ownership_owner_id FOREIGN KEY (owner_id) REFERENCES public.legal_entity(id);

ALTER TABLE ONLY public.participation
    ADD CONSTRAINT fk_participation_legal_entity_id FOREIGN KEY (legal_entity_id) REFERENCES public.legal_entity(id);

ALTER TABLE ONLY public.participation
    ADD CONSTRAINT fk_participation_person_id FOREIGN KEY (person_id) REFERENCES public.natural_person(id);
