-- Silver: typed and checked. Materialized views, so a code change re-processes every bronze row.
-- The broker-system exports use ISO dates (2026-11-30) and plain numbers with a decimal point (1234.56).
-- Checks that stop the run (FAIL UPDATE): a status the pipeline doesn't know, and amounts that aren't plain numbers.
USE SCHEMA silver;

CREATE OR REFRESH MATERIALIZED VIEW clients
COMMENT 'One row per client of E1 and E2. Synthetic Talwerk data.'
AS SELECT
  entity_id,
  client_no,
  trim(client_name)                         AS client_name,
  legal_form,
  segment,
  industry,
  postcode,
  city,
  CAST(NULLIF(client_since, '') AS DATE)    AS client_since,
  NULLIF(note, '')                          AS note
FROM bronze.ams_clients;

CREATE OR REFRESH MATERIALIZED VIEW contracts (
  CONSTRAINT known_status EXPECT (status IN ('active', 'notice_given', 'ended', 'cancelled', 'switched', 'transferred')) ON VIOLATION FAIL UPDATE,
  CONSTRAINT active_contract_not_expired EXPECT (status <> 'active' OR end_date IS NULL OR end_date >= DATE'${as_of_date}'),
  CONSTRAINT product_mapped EXPECT (lob_code IS NOT NULL)
)
COMMENT 'One row per contract of E1 and E2, including ended ones, from the contract master. Synthetic Talwerk data.'
AS SELECT
  c.entity_id,
  c.contract_no,
  c.client_no,
  i.insurer_id,
  split_part(c.product, ' ', 1)                         AS product_code,
  m.lob_code,
  CAST(NULLIF(c.start_date, '') AS DATE)                AS start_date,
  CAST(NULLIF(c.end_date, '') AS DATE)                  AS end_date,
  c.status,
  c.payment_frequency,
  CAST(c.annual_net_premium AS DECIMAL(18,2))           AS annual_net_premium_usd,
  CAST(c.commission_rate_pct AS DECIMAL(9,4)) / 100     AS commission_rate,
  NULLIF(c.predecessor_contract_no, '')                 AS predecessor_contract_no,
  NULLIF(c.cancellation_reason, '')                     AS cancellation_reason
FROM bronze.ams_contracts c
LEFT JOIN bronze.ref_insurers i ON instr(concat('|', i.name_variants, '|'), concat('|', c.insurer, '|')) > 0
LEFT JOIN bronze.ref_product_map m ON m.entity_id = c.entity_id AND m.source_product_code = split_part(c.product, ' ', 1);

CREATE OR REFRESH MATERIALIZED VIEW contract_snapshots (
  CONSTRAINT known_status EXPECT (status IN ('active', 'notice_given', 'suspended')) ON VIOLATION FAIL UPDATE,
  CONSTRAINT amounts_are_plain_numbers EXPECT (regexp_like(premium_text, '^-?[0-9]+[.][0-9]{2}$') AND regexp_like(commission_text, '^-?[0-9]+[.][0-9]{2}$')) ON VIOLATION FAIL UPDATE,
  CONSTRAINT premium_not_negative EXPECT (annual_net_premium_usd >= 0),
  CONSTRAINT product_mapped EXPECT (lob_code IS NOT NULL)
)
COMMENT 'One row per contract in force at each month-end (the book), E1 and E2. Synthetic Talwerk data.'
AS SELECT
  s.entity_id,
  CAST(regexp_extract(s.source_file, '[0-9]{4}-[0-9]{2}-[0-9]{2}', 0) AS DATE)  AS snapshot_date,
  s.contract_no,
  s.client_no,
  i.insurer_id,
  split_part(s.product, ' ', 1)                         AS product_code,
  m.lob_code,
  s.status,
  s.annual_net_premium                                  AS premium_text,
  s.annual_commission                                   AS commission_text,
  try_cast(s.annual_net_premium AS DECIMAL(18,2))       AS annual_net_premium_usd,
  try_cast(s.annual_commission AS DECIMAL(18,2))        AS annualised_commission_usd
FROM bronze.ams_contract_list s
LEFT JOIN bronze.ref_insurers i ON instr(concat('|', i.name_variants, '|'), concat('|', s.insurer, '|')) > 0
LEFT JOIN bronze.ref_product_map m ON m.entity_id = s.entity_id AND m.source_product_code = split_part(s.product, ' ', 1);

CREATE OR REFRESH MATERIALIZED VIEW commission_bookings
COMMENT 'Commission lines booked in the broker systems of E1 and E2, from insurer statements. Synthetic Talwerk data.'
AS SELECT
  b.entity_id,
  b.booking_no                                          AS booking_id,
  b.contract_no,
  b.client_no,
  i.insurer_id,
  b.statement_no,
  CAST(NULLIF(b.statement_date, '') AS DATE)            AS statement_date,
  b.booking_period,
  b.booking_type,
  CAST(b.premium AS DECIMAL(18,2))                      AS premium_usd,
  CAST(b.commission AS DECIMAL(18,2))                   AS commission_usd
FROM bronze.ams_commission_bookings b
LEFT JOIN bronze.ref_insurers i ON instr(concat('|', i.name_variants, '|'), concat('|', b.insurer, '|')) > 0;

CREATE OR REFRESH MATERIALIZED VIEW gl (
  CONSTRAINT known_scenario EXPECT (scenario IN ('ACT', 'BUD'))
)
COMMENT 'GL lines for E1 (2100) and E2 (2200): actuals and the 2026 budget. Revenue positive, costs negative. Synthetic Talwerk data.'
AS SELECT
  company_code,
  entity_id,
  period,
  scenario,
  account_id,
  account_name,
  pl_line,
  source,
  consolidation_status,
  CAST(amount_usd AS DECIMAL(18,2)) AS amount_usd
FROM bronze.gl_extract;
