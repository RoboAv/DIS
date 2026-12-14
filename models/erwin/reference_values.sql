-- Initial values for the reference tables after logical_schema.sql.

INSERT INTO application_channel (code, name) VALUES
    ('online_bank', 'интернет-банк'),
    ('office', 'офис'),
    ('manager', 'менеджер');

INSERT INTO assessment_purpose (code, name) VALUES
    ('initial_review', 'первичное рассмотрение'),
    ('limit_increase', 'увеличение лимита'),
    ('extension', 'пролонгация'),
    ('collateral_replacement', 'замена обеспечения');

INSERT INTO check_type (code, name) VALUES
    ('identification', 'идентификация'),
    ('law_115_fz', 'проверка требований 115-ФЗ'),
    ('credit_history', 'проверка кредитной истории'),
    ('court_records', 'проверка судебных сведений'),
    ('tax_records', 'проверка налоговых сведений'),
    ('licence', 'проверка лицензии');

INSERT INTO currency (code, name) VALUES
    ('RUB', 'российский рубль'),
    ('USD', 'доллар США'),
    ('EUR', 'евро');
