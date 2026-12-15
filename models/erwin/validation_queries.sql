-- [01a] Карточка организации
SELECT id, name, legal_form, status, licence
FROM legal_entity
WHERE tin = '0000000001';

-- [01b] Участия организации
SELECT p.id, p.person_id, n.last_name, n.first_name, n.patronymic, p.role, p.ownership_share
FROM legal_entity AS e
JOIN participation AS p ON p.legal_entity_id = e.id
JOIN natural_person AS n ON n.id = p.person_id
WHERE e.tin = '0000000001'
ORDER BY p.id;

-- [02] Заявки по статусу и периоду
SELECT a.number, a.application_date, c.name AS channel, a.amount,
       p.name AS purpose, t.product
FROM application AS a
JOIN application_channel AS c ON c.code = a.channel_code
JOIN assessment_purpose AS p ON p.code = a.purpose_code
JOIN credit_terms AS t ON t.id = a.credit_terms_id
WHERE a.status = 'completed'
  AND a.application_date BETWEEN DATE '2026-02-01' AND DATE '2026-02-28'
ORDER BY a.application_date, a.number;

-- [03a] Рёбра цепочки владения
WITH RECURSIVE edges AS (
    SELECT id, owner_id, owned_entity_id, share FROM ownership WHERE owner_id = 1
    UNION
    SELECT o.id, o.owner_id, o.owned_entity_id, o.share
    FROM edges AS e JOIN ownership AS o ON o.owner_id = e.owned_entity_id
)
SELECT * FROM edges ORDER BY id;

-- [03b] Участия организаций цепочки
WITH RECURSIVE organizations(id) AS (
    SELECT id FROM legal_entity WHERE id = 1
    UNION
    SELECT o.owned_entity_id
    FROM organizations AS e JOIN ownership AS o ON o.owner_id = e.id
)
SELECT p.id, p.legal_entity_id, p.person_id, n.last_name, n.first_name,
       n.patronymic, p.role, p.ownership_share
FROM organizations AS e
JOIN participation AS p ON p.legal_entity_id = e.id
JOIN natural_person AS n ON n.id = p.person_id
ORDER BY p.legal_entity_id, p.id;

-- [03c] Косвенная доля по отдельным путям
WITH RECURSIVE paths(entity_id, route, fraction) AS (
    SELECT id, ARRAY[id], 1::numeric FROM legal_entity WHERE id = 1
    UNION ALL
    SELECT o.owned_entity_id, p.route || o.owned_entity_id, p.fraction * o.share / 100
    FROM paths AS p JOIN ownership AS o ON o.owner_id = p.entity_id
    WHERE NOT o.owned_entity_id = ANY(p.route)
)
SELECT array_to_string(route, ' > ') AS route, round(fraction * 100, 4) AS share_pct
FROM paths WHERE cardinality(route) > 2 ORDER BY route;

-- [04a] Карточка пакета заявки
SELECT a.id AS application_id, e.name, e.tin, t.id AS terms_id,
       t.product, t.currency_code, t.amount_limit, t.term_limit_months, t.collateral_required
FROM application AS a
JOIN legal_entity AS e ON e.id = a.legal_entity_id
JOIN credit_terms AS t ON t.id = a.credit_terms_id
WHERE a.id = 10;

-- [04b] Обязательные проверки заявки
SELECT id, type_code, rule, source, checked_on, result
FROM mandatory_check WHERE application_id = 10 ORDER BY id;

-- [04c] Учтённые показатели заявки
SELECT ia.id, ia.indicator_id, i.kind, i.value, ia.weight, ia.threshold, ia.outcome
FROM indicator_assessment AS ia JOIN indicator AS i ON i.id = ia.indicator_id
WHERE ia.application_id = 10 ORDER BY ia.id;

-- [04d] Заключения по заявке
SELECT id, valid_until, refusal_reason, result, risk_level
FROM conclusion WHERE application_id = 10 ORDER BY id;

-- [05] Число заключений по результатам
SELECT c.result, count(*) AS conclusions
FROM application AS a
JOIN conclusion AS c ON c.application_id = a.id
WHERE a.application_date BETWEEN DATE '2026-01-01' AND DATE '2026-12-31'
GROUP BY c.result ORDER BY c.result;

-- [06] Средняя сумма заявки по продукту и валюте
SELECT t.product, t.currency_code, round(avg(a.amount), 2) AS average_amount
FROM application AS a JOIN credit_terms AS t ON t.id = a.credit_terms_id
GROUP BY t.product, t.currency_code ORDER BY t.currency_code, t.product;

-- [07] Число заявок по дню недели и месяцу
WITH counts AS (
    SELECT extract(month FROM application_date)::integer AS month_no,
           extract(isodow FROM application_date)::integer AS weekday_no,
           count(*) AS applications
    FROM application GROUP BY 1, 2
)
SELECT m.month_no, w.weekday_no, coalesce(c.applications, 0) AS applications
FROM generate_series(1, 12) AS m(month_no)
CROSS JOIN generate_series(1, 7) AS w(weekday_no)
LEFT JOIN counts AS c USING (month_no, weekday_no)
ORDER BY m.month_no, w.weekday_no;

-- [08] Число заявок по каналам подачи
SELECT c.code, c.name, count(a.id) AS applications
FROM application_channel AS c
LEFT JOIN application AS a ON a.channel_code = c.code
GROUP BY c.code, c.name ORDER BY c.code;

-- [09] Среднее число проверок по цели
WITH checks AS (
    SELECT a.id, a.purpose_code, count(c.id) AS check_count
    FROM application AS a
    LEFT JOIN mandatory_check AS c ON c.application_id = a.id
    WHERE a.status <> 'draft'
    GROUP BY a.id, a.purpose_code
)
SELECT p.code, p.name, round(avg(c.check_count), 2) AS average_checks
FROM checks AS c JOIN assessment_purpose AS p ON p.code = c.purpose_code
GROUP BY p.code, p.name ORDER BY p.code;

-- [10] Самая частая причина отказа
WITH counts AS (
    SELECT refusal_reason, count(*) AS refusals
    FROM conclusion
    WHERE result = 'refused' AND NULLIF(btrim(refusal_reason), '') IS NOT NULL
    GROUP BY refusal_reason
)
SELECT refusal_reason, refusals FROM counts
WHERE refusals = (SELECT max(refusals) FROM counts)
ORDER BY refusal_reason;
