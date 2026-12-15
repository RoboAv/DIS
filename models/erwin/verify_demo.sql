\set ON_ERROR_STOP on
-- Read-only checks of the chapter 6 fixture. Stop at the first inconsistency.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT current_database(), current_user, current_setting('server_version') AS version,
       current_setting('server_encoding') AS encoding, inet_server_port() AS port;

DO $$
DECLARE
    r record;
    n bigint;
    total bigint := 0;
    tables integer := 0;
    keys integer := 0;
BEGIN
    FOR r IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
        EXECUTE format('SELECT count(*) FROM public.%I', r.tablename) INTO n;
        IF n = 0 THEN RAISE EXCEPTION 'Empty table: %', r.tablename; END IF;
        total := total + n;
        tables := tables + 1;
    END LOOP;
    IF tables <> 21 THEN RAISE EXCEPTION 'Unexpected table count: %', tables; END IF;
    -- Each foreign key in this model references a single PK column.
    FOR r IN
        SELECT k.conname, k.conrelid::regclass AS child, k.confrelid::regclass AS parent,
               a.attname AS fk, b.attname AS pk, cardinality(k.conkey) AS width
        FROM pg_constraint k
        JOIN pg_attribute a ON a.attrelid = k.conrelid AND a.attnum = k.conkey[1]
        JOIN pg_attribute b ON b.attrelid = k.confrelid AND b.attnum = k.confkey[1]
        WHERE k.connamespace = 'public'::regnamespace AND k.contype = 'f'
    LOOP
        IF r.width <> 1 THEN RAISE EXCEPTION 'Composite key: %', r.conname; END IF;
        EXECUTE format('SELECT count(*) FROM %s c LEFT JOIN %s p ON c.%I = p.%I
                        WHERE c.%I IS NOT NULL AND p.%I IS NULL',
                        r.child, r.parent, r.fk, r.pk, r.fk, r.pk) INTO n;
        IF n <> 0 THEN RAISE EXCEPTION 'Broken references: % (%)', r.conname, n; END IF;
        keys := keys + 1;
    END LOOP;
    IF keys <> 26 THEN RAISE EXCEPTION 'Unexpected FK count: %', keys; END IF;
    RAISE NOTICE 'Tables: %, rows: %, foreign keys: %, broken references: 0', tables, total, keys;

    IF total <> 351 OR (SELECT count(*) FROM application) <> 27 OR (SELECT count(*) FROM mandatory_check) <> 95
       OR (SELECT count(*) FROM conclusion) <> 23 THEN
        RAISE EXCEPTION 'Unexpected demo counts';
    END IF;
    IF EXISTS (
        SELECT 1 FROM application a JOIN credit_terms t ON a.credit_terms_id = t.id
        WHERE a.amount > t.amount_limit OR a.term_months > t.term_limit_months
           OR (t.collateral_required AND NOT EXISTS
               (SELECT FROM collateral WHERE application_id = a.id))
    ) THEN RAISE EXCEPTION 'Credit terms violated'; END IF;
    IF EXISTS (
        SELECT 1 FROM (
            SELECT owned_entity_id AS entity, share FROM ownership
            UNION ALL
            SELECT legal_entity_id, ownership_share FROM participation WHERE role = 'founder'
        ) AS stakes GROUP BY entity HAVING sum(share) > 100
    ) THEN RAISE EXCEPTION 'Direct ownership exceeds 100 percent'; END IF;
    IF EXISTS (
        SELECT 1 FROM application a
        WHERE (a.status NOT IN ('draft', 'cancelled')) <>
              EXISTS (SELECT FROM mandatory_check WHERE application_id = a.id)
           OR (a.status NOT IN ('draft', 'cancelled')) <>
              COALESCE((SELECT sum(weight) = 1 FROM indicator_assessment WHERE application_id = a.id), false)
    ) THEN RAISE EXCEPTION 'Missing checks or incorrect indicator weights'; END IF;
    IF EXISTS (
        SELECT 1 FROM mandatory_check m JOIN application a ON a.id = m.application_id
        LEFT JOIN participation p ON p.id = m.participation_id
        LEFT JOIN consent c ON c.id = m.consent_id
        WHERE c.id IS NULL OR c.status <> 'active' OR m.checked_on > c.valid_until
           OR m.checked_on < a.application_date
           OR (p.id IS NULL AND c.legal_entity_id IS DISTINCT FROM a.legal_entity_id)
           OR (p.id IS NOT NULL AND (p.legal_entity_id <> a.legal_entity_id
                                     OR c.person_id IS DISTINCT FROM p.person_id))
    ) THEN RAISE EXCEPTION 'Invalid check date or consent'; END IF;
    IF EXISTS (
        SELECT 1 FROM indicator_assessment ia JOIN indicator i ON i.id = ia.indicator_id
        JOIN application a ON a.id = ia.application_id
        JOIN financial_statement s ON s.id = i.financial_statement_id
        WHERE s.legal_entity_id <> a.legal_entity_id
           OR (ia.outcome = 'strengthens') <> (i.value >= ia.threshold)
    ) THEN RAISE EXCEPTION 'Indicator assessment inconsistent with demo rule'; END IF;
    IF EXISTS (
        SELECT 1 FROM application a LEFT JOIN conclusion c ON c.application_id = a.id
        WHERE (a.status IN ('completed','refused','expired')) <> (c.id IS NOT NULL)
           OR (c.result = 'refused') <> (a.status = 'refused')
           OR (c.result = 'refused') <> (
               EXISTS (SELECT FROM mandatory_check WHERE application_id = a.id AND result = 'failed')
               OR EXISTS (SELECT FROM indicator_assessment WHERE application_id = a.id AND outcome = 'blocks'))
    ) THEN RAISE EXCEPTION 'Decision conflicts with status, checks or indicators'; END IF;
END $$;
SELECT status, count(*) AS applications FROM application GROUP BY status ORDER BY status;
COMMIT;
