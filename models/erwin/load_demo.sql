\set ON_ERROR_STOP on
BEGIN;

-- Stable demo identifiers produce identical rows on a clean schema.
-- A repeated load into a populated schema fails and rolls back in full.
\ir reference_values.sql

INSERT INTO legal_entity
SELECT i, (ARRAY['Вектор Демо','Север Демо','Спектр Демо','Ритм Демо','Маяк Демо',
                 'Контур Демо','Каскад Демо','Исток Демо','Горизонт Демо'])[i],
       CASE WHEN i % 3 = 0 THEN 'АО' ELSE 'ООО' END,
       lpad(i::text, 10, '0'), lpad(i::text, 13, '0'), '62.01', 'active',
       'Учебный адрес ' || i, CASE WHEN i = 1 THEN 'ЛИЦ-ДЕМО-01' END
FROM generate_series(1, 9) AS g(i);

INSERT INTO natural_person
SELECT i, (ARRAY['Иванов','Соколова','Титов','Орлова','Крылов','Денисова',
                 'Морозов','Фомина','Павлов','Смирнова','Котов','Кузнецова'])[i],
       (ARRAY['Павел','Анна','Пётр','Юлия','Илья','Ирина',
               'Роман','Елена','Антон','Мария','Сергей','Вера'])[i],
       CASE WHEN i % 3 <> 0 THEN CASE WHEN i % 2 = 1 THEN 'Олегович' ELSE 'Олеговна' END END,
       '0000', lpad(i::text, 6, '0'), DATE '1984-01-01' + 218 * i, 'РФ', 'Учебный адрес ' || i
FROM generate_series(1, 12) AS g(i);

INSERT INTO user_account VALUES
    (1, 'demo-analyst', '!demo-disabled!', 'credit_analyst', 'blocked'),
    (2, 'demo-monitor', '!demo-disabled!', 'financial_monitoring_specialist', 'blocked'),
    (3, 'demo-underwriter', '!demo-disabled!', 'underwriter', 'blocked');

INSERT INTO participation
SELECT i, i, 1 + (i - 1) % 9,
       CASE WHEN i % 2 = 1 THEN 'founder' ELSE 'director' END::participation_role,
       CASE WHEN i % 2 = 1 THEN (25 + i)::numeric END, 'Учебное решение участников'
FROM generate_series(1, 12) AS g(i);

INSERT INTO ownership VALUES
    (1, 1, 2, 60, 'Учебный реестр долей'), (2, 1, 3, 25, 'Учебный реестр долей'),
    (3, 2, 4, 40, 'Учебный реестр долей'), (4, 3, 4, 20, 'Учебный реестр долей'),
    (5, 4, 5, 55, 'Учебный реестр долей');

INSERT INTO consent
SELECT id, NULL::bigint, id, 'Валидация для кредита', 'Учебное согласие', DATE '2027-01-01', 'active'::consent_status
FROM legal_entity
UNION ALL
SELECT 100 + id, id, NULL::bigint, 'Валидация для кредита', 'Учебное согласие', DATE '2027-01-01', 'active'
FROM natural_person;

INSERT INTO financial_statement
SELECT i, i, 'Учебная бухгалтерская отчётность', DATE '2025-01-01', DATE '2025-12-31',
       'RUB', DATE '2026-01-15'
FROM generate_series(1, 9) AS g(i);

INSERT INTO indicator
SELECT i, CASE WHEN i <= 18 THEN 1 + (i - 1) % 9 END,
       CASE WHEN i > 18 THEN 'Налоговая задолженность'
            WHEN i <= 9 THEN 'Выручка' ELSE 'Ликвидность' END,
       DATE '2025-01-01', DATE '2025-12-31',
       CASE WHEN i <= 9 THEN (750000 * i)::numeric WHEN i <= 18 THEN 1 + i / 20.0 ELSE 50000 * (i - 18) END,
       CASE WHEN i <= 18 THEN 'Учебная отчётность' ELSE 'Учебные налоговые сведения' END,
       DATE '2026-01-16'
FROM generate_series(1, 22) AS g(i);

INSERT INTO credit_terms VALUES
    (1, 'Оборотный кредит', 'RUB', 5000000, 24, false),
    (2, 'Инвестиционный кредит', 'RUB', 10000000, 60, true),
    (3, 'Кредитная линия', 'RUB', 15000000, 36, false),
    (4, 'Кредитная линия', 'USD', 200000, 24, false);

WITH samples(id, dt, terms, channel, amount, purpose) AS (VALUES
    (1,  DATE '2026-02-02', 1, 'online_bank', 1500000, 'initial_review'),
    (2,  DATE '2026-02-03', 2, 'office',      4200000, 'limit_increase'),
    (3,  DATE '2026-02-04', 1, 'online_bank', 2200000, 'extension'),
    (4,  DATE '2026-02-09', 3, 'online_bank', 5300000, 'initial_review'),
    (5,  DATE '2026-03-06', 4, 'office',        85000, 'limit_increase'),
    (6,  DATE '2026-03-12', 2, 'online_bank', 6500000, 'collateral_replacement'),
    (7,  DATE '2026-03-16', 3, 'online_bank', 6800000, 'initial_review'),
    (8,  DATE '2026-03-23', 1, 'office',      2600000, 'extension'),
    (9,  DATE '2026-04-04', 4, 'online_bank',  130000, 'limit_increase'),
    (10, DATE '2026-04-06', 2, 'online_bank', 7400000, 'collateral_replacement'),
    (11, DATE '2026-04-07', 1, 'office',      1650000, 'initial_review'),
    (12, DATE '2026-04-10', 3, 'online_bank', 7500000, 'extension'),
    (13, DATE '2026-04-13', 4, 'online_bank',  100000, 'initial_review'),
    (14, DATE '2026-05-04', 1, 'online_bank', 2100000, 'extension'),
    (15, DATE '2026-05-09', 2, 'office',      9000000, 'collateral_replacement'),
    (16, DATE '2026-05-12', 3, 'online_bank', 4400000, 'limit_increase'),
    (17, DATE '2026-05-18', 1, 'office',      3100000, 'extension'),
    (18, DATE '2026-05-24', 3, 'online_bank', 5800000, 'initial_review'),
    (19, DATE '2026-01-19', 1, 'manager',     900000, 'initial_review'),
    (20, DATE '2026-01-21', 3, 'online_bank', 3900000, 'extension'),
    (21, DATE '2026-01-22', 4, 'manager',      95000, 'limit_increase'),
    (22, DATE '2026-01-28', 2, 'office',      8700000, 'initial_review'),
    (23, DATE '2026-02-18', 1, 'manager',    1850000, 'extension'),
    (24, DATE '2026-03-17', 3, 'online_bank', 5500000, 'initial_review'),
    (25, DATE '2026-04-22', 2, 'manager',    6200000, 'collateral_replacement'),
    (26, DATE '2026-05-05', 1, 'online_bank', 1200000, 'initial_review'),
    (27, DATE '2026-05-13', 4, 'office',       75000, 'extension')
)
INSERT INTO application
SELECT id, 1 + (id - 1) % 9, terms, 'ЗАЯВ-' || lpad(id::text, 3, '0'), dt, channel, amount,
       CASE WHEN terms = 2 THEN 36 ELSE 18 END,
       CASE WHEN id IN (3, 6, 9, 10, 13, 24) THEN 'refused'
            WHEN id = 19 THEN 'expired'
            WHEN id <= 13 OR id >= 20 THEN 'completed' WHEN id IN (14, 15) THEN 'under_review'
            WHEN id = 17 THEN 'cancelled' ELSE 'draft' END::application_status,
       purpose
FROM samples;

INSERT INTO mandatory_check
SELECT a.id * 10 + k, a.id, c.id, CASE WHEN k = 1 THEN p.id END, t.code, 'Правило ' || t.name,
       CASE WHEN a.id IN (3, 6, 9, 13) AND k = 1 THEN 'failed'
            WHEN a.id = 24 AND k = 5 THEN 'failed' ELSE 'passed' END::check_result,
       CASE WHEN k = 1 THEN 'Учебные документы' ELSE 'Учебный источник' END,
       a.application_date + k
FROM application AS a
CROSS JOIN LATERAL generate_series(1, 2 + (a.id % 5)::integer) AS n(k)
JOIN check_type AS t ON t.code = (ARRAY['identification','law_115_fz','credit_history','court_records','tax_records','licence'])[k]
LEFT JOIN participation AS p ON p.id = a.legal_entity_id AND p.legal_entity_id = a.legal_entity_id
JOIN consent AS c ON c.id = CASE WHEN k = 1 AND p.id IS NOT NULL THEN 100 + p.person_id ELSE a.legal_entity_id END
WHERE a.status NOT IN ('draft', 'cancelled');

INSERT INTO indicator_assessment
SELECT a.id * 10 + k, a.legal_entity_id + (k - 1) * 9, a.id,
       CASE WHEN k = 1 THEN 0.6 ELSE 0.4 END,
       CASE WHEN k = 1 THEN 500000 WHEN a.id = 10 THEN 1.6
            WHEN a.id % 3 = 0 THEN 2.0 ELSE 1.2 END,
       CASE WHEN a.id = 10 AND k = 2 THEN 'blocks'
            WHEN a.id % 3 = 0 AND k = 2 THEN 'weakens' ELSE 'strengthens' END::assessment_outcome
FROM application AS a CROSS JOIN generate_series(1, 2) AS n(k)
WHERE a.status NOT IN ('draft', 'cancelled');

INSERT INTO corporate_approval
SELECT id, id, 'Решение участников', application_date + 1, 'major', amount
FROM application WHERE credit_terms_id = 2;

INSERT INTO collateral
SELECT id, id, 'Залог', 'Учебный объект ' || id, amount * 1.25,
       CASE WHEN id = 6 THEN 'Учебная отметка' END
FROM application WHERE credit_terms_id = 2;

INSERT INTO conclusion
SELECT id, id,
       CASE WHEN status = 'refused' THEN 'refused'
            WHEN id IN (2, 4, 8, 21, 25) THEN 'approved_with_conditions' ELSE 'approved' END::conclusion_result,
       CASE WHEN id IN (3, 9, 10, 24) THEN 'high' WHEN id IN (6, 13) THEN 'critical'
            WHEN id IN (2, 4, 8, 21, 25) THEN 'medium' ELSE 'low' END::risk_level,
       application_date + 30,
       CASE WHEN id IN (3, 6, 9) THEN 'Не пройдена идентификация'
            WHEN id = 10 THEN 'Показатель ниже порога'
            WHEN id = 13 THEN 'Документы требуют уточнения'
            WHEN id = 24 THEN 'Налоговая задолженность' END
FROM application WHERE status IN ('completed','refused','expired');

INSERT INTO conclusion VALUES (40, 4, 'approved', 'low', DATE '2026-03-20', NULL);

INSERT INTO check_document
SELECT id, id, 'Проверка-' || id || '.pdf', 'demo/check/' || id || '.pdf', 'Справка', checked_on
FROM mandatory_check WHERE id % 10 = 1;

INSERT INTO interim_result
SELECT id, id, 2, 'Проверены реквизиты в учебном наборе', checked_on
FROM mandatory_check WHERE id % 10 = 1 AND id < 100;

COMMIT;
SELECT format('ANALYZE %I.%I;', schemaname, tablename)
FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename
\gexec
