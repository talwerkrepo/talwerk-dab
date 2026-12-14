-- Gold: the tables the twin, the dashboard and the daily check read.
USE SCHEMA gold;

CREATE OR REFRESH MATERIALIZED VIEW book_monthly
COMMENT 'Book of business per partner, month-end and line of business: contracts, clients, annual net premium and annualised commission. Synthetic Talwerk data.'
AS SELECT
  s.entity_id,
  s.snapshot_date,
  s.lob_code,
  m.lob_name,
  COUNT(*)                                    AS contracts,
  COUNT(DISTINCT s.client_no)                 AS clients,
  CAST(SUM(s.annual_net_premium_usd) AS DECIMAL(18,2))     AS premium_usd,
  CAST(SUM(s.annualised_commission_usd) AS DECIMAL(18,2))  AS commission_book_usd
FROM silver.contract_snapshots s
LEFT JOIN (SELECT DISTINCT lob_code, lob_name FROM bronze.ref_product_map) m ON m.lob_code = s.lob_code
GROUP BY s.entity_id, s.snapshot_date, s.lob_code, m.lob_name;

CREATE OR REFRESH MATERIALIZED VIEW partner_monthly
COMMENT 'Book of business per partner and month-end: contracts, clients, annual net premium and annualised commission. Synthetic Talwerk data.'
AS SELECT
  entity_id,
  snapshot_date,
  COUNT(*)                                                 AS contracts,
  COUNT(DISTINCT client_no)                                AS clients,
  CAST(SUM(annual_net_premium_usd) AS DECIMAL(18,2))       AS premium_usd,
  CAST(SUM(annualised_commission_usd) AS DECIMAL(18,2))    AS commission_book_usd
FROM silver.contract_snapshots
GROUP BY entity_id, snapshot_date;

CREATE OR REFRESH MATERIALIZED VIEW growth_bridge
COMMENT 'Commission book growth bridge per partner over the last 12 months, one row per step: opening, new business, lost business, price and exposure, carrier switch, closing. Synthetic Talwerk data.'
AS WITH dates AS (
  SELECT MAX(snapshot_date) AS t1, last_day(add_months(MAX(snapshot_date), -12)) AS t0 FROM silver.contract_snapshots
),
s0 AS (SELECT s.entity_id, s.contract_no, s.annualised_commission_usd AS v
       FROM silver.contract_snapshots s JOIN dates d ON s.snapshot_date = d.t0),
s1 AS (SELECT s.entity_id, s.contract_no, s.annualised_commission_usd AS v, c.predecessor_contract_no
       FROM silver.contract_snapshots s JOIN dates d ON s.snapshot_date = d.t1
       LEFT JOIN silver.contracts c ON c.entity_id = s.entity_id AND c.contract_no = s.contract_no),
s1k AS (  -- a contract that replaced one in force at t0 (carrier switch) is matched to its predecessor
  SELECT s1.*, CASE WHEN p.contract_no IS NOT NULL THEN s1.predecessor_contract_no ELSE s1.contract_no END AS match_no
  FROM s1 LEFT JOIN s0 p ON p.entity_id = s1.entity_id AND p.contract_no = s1.predecessor_contract_no
),
pairs AS (
  SELECT COALESCE(s1k.entity_id, s0.entity_id) AS entity_id,
         COALESCE(s0.v, 0) AS v0, COALESCE(s1k.v, 0) AS v1,
         CASE WHEN s0.contract_no IS NOT NULL AND s1k.contract_no = s0.contract_no THEN 'price_and_exposure'
              WHEN s0.contract_no IS NOT NULL AND s1k.contract_no IS NOT NULL THEN 'carrier_switch'
              WHEN s1k.contract_no IS NULL THEN 'lost_business'
              ELSE 'new_business' END AS bucket
  FROM s0 FULL OUTER JOIN s1k ON s1k.entity_id = s0.entity_id AND s1k.match_no = s0.contract_no
),
b AS (
  SELECT entity_id,
         SUM(v0)                                                            AS opening,
         SUM(CASE WHEN bucket = 'new_business' THEN v1 ELSE 0 END)          AS new_business,
         -SUM(CASE WHEN bucket = 'lost_business' THEN v0 ELSE 0 END)        AS lost_business,
         SUM(CASE WHEN bucket = 'price_and_exposure' THEN v1 - v0 ELSE 0 END) AS price_and_exposure,
         SUM(CASE WHEN bucket = 'carrier_switch' THEN v1 - v0 ELSE 0 END)   AS carrier_switch,
         SUM(v1)                                                            AS closing
  FROM pairs GROUP BY entity_id
)
SELECT b.entity_id, d.t0 AS from_date, d.t1 AS to_date, k.step, k.bucket,
       CAST(CASE k.bucket WHEN 'opening' THEN b.opening WHEN 'new_business' THEN b.new_business
                          WHEN 'lost_business' THEN b.lost_business WHEN 'price_and_exposure' THEN b.price_and_exposure
                          WHEN 'carrier_switch' THEN b.carrier_switch ELSE b.closing END AS DECIMAL(18,2)) AS amount_usd
FROM b CROSS JOIN dates d
CROSS JOIN (SELECT 1 AS step, 'opening' AS bucket UNION ALL SELECT 2, 'new_business' UNION ALL SELECT 3, 'lost_business'
            UNION ALL SELECT 4, 'price_and_exposure' UNION ALL SELECT 5, 'carrier_switch' UNION ALL SELECT 6, 'closing') k;

CREATE OR REFRESH MATERIALIZED VIEW commission_recon
COMMENT 'Commission booked in the AMS broker systems vs GL account 4400 (commission income), per partner and month. Synthetic Talwerk data.'
AS WITH ams AS (
  SELECT entity_id, booking_period AS period, SUM(commission_usd) AS ams_usd FROM silver.commission_bookings GROUP BY entity_id, booking_period
),
gl AS (
  SELECT entity_id, period, SUM(amount_usd) AS gl_usd,
         SUM(CASE WHEN source = 'manual' THEN amount_usd ELSE 0 END) AS gl_manual_usd
  FROM silver.gl WHERE scenario = 'ACT' AND account_id = '4400' GROUP BY entity_id, period
)
SELECT gl.entity_id, gl.period,
       CAST(COALESCE(ams.ams_usd, 0) AS DECIMAL(18,2))             AS ams_commission_usd,
       CAST(gl.gl_usd AS DECIMAL(18,2))                             AS gl_commission_usd,
       CAST(gl.gl_usd - COALESCE(ams.ams_usd, 0) AS DECIMAL(18,2))  AS difference_usd,
       CAST(gl.gl_manual_usd AS DECIMAL(18,2))                      AS gl_manual_usd
FROM gl LEFT JOIN ams ON ams.entity_id = gl.entity_id AND ams.period = gl.period;

CREATE OR REFRESH MATERIALIZED VIEW pl_monthly
COMMENT 'P&L per partner, month and P&L line: actual and budget (the budget covers 2026). Revenue positive, costs negative. Synthetic Talwerk data.'
AS SELECT entity_id, period, pl_line,
          CAST(SUM(CASE WHEN scenario = 'ACT' THEN amount_usd ELSE 0 END) AS DECIMAL(18,2)) AS actual_usd,
          CAST(SUM(CASE WHEN scenario = 'BUD' THEN amount_usd END) AS DECIMAL(18,2))        AS budget_usd
FROM silver.gl
GROUP BY entity_id, period, pl_line;

CREATE OR REFRESH MATERIALIZED VIEW top_clients (
  entity_id STRING,
  client_rank INT,
  client_name STRING MASK ${catalog_name}.gold.mask_client_name,
  segment STRING,
  commission_book_usd DECIMAL(18,2)
)
COMMENT 'Ten largest clients per partner by annualised commission at the latest month-end. Client names are masked for everyone outside the workspace admins group. Synthetic Talwerk data.'
AS SELECT entity_id, CAST(client_rank AS INT) AS client_rank, client_name, segment, commission_book_usd
FROM (
  SELECT s.entity_id, c.client_name, c.segment,
         CAST(SUM(s.annualised_commission_usd) AS DECIMAL(18,2)) AS commission_book_usd,
         ROW_NUMBER() OVER (PARTITION BY s.entity_id ORDER BY SUM(s.annualised_commission_usd) DESC) AS client_rank
  FROM silver.contract_snapshots s
  JOIN silver.clients c ON c.entity_id = s.entity_id AND c.client_no = s.client_no
  WHERE s.snapshot_date = (SELECT MAX(snapshot_date) FROM silver.contract_snapshots)
  GROUP BY s.entity_id, c.client_name, c.segment
) r
WHERE client_rank <= 10;

CREATE OR REFRESH MATERIALIZED VIEW data_quality
COMMENT 'Data-quality counts per partner, the same rules as the pipeline expectations. Columns: entity_id is the partner, check_name the rule, rows_flagged the number of rows that break it, as_of_date the as-of date the checks use (the pipeline''s as_of_date setting), refreshed_at when the pipeline last refreshed this table. Synthetic Talwerk data.'
AS SELECT entity_id, check_name, CAST(rows_flagged AS BIGINT) AS rows_flagged,
          DATE'${as_of_date}' AS as_of_date,
          current_timestamp() AS refreshed_at
FROM (
  SELECT entity_id, 'active contract past its end date' AS check_name,
         SUM(CASE WHEN status = 'active' AND end_date < DATE'${as_of_date}' THEN 1 ELSE 0 END) AS rows_flagged
  FROM silver.contracts GROUP BY entity_id
  UNION ALL
  SELECT entity_id, 'negative annual premium in a month-end list',
         SUM(CASE WHEN annual_net_premium_usd < 0 THEN 1 ELSE 0 END)
  FROM silver.contract_snapshots GROUP BY entity_id
  UNION ALL
  SELECT entity_id, 'product code without a line of business',
         SUM(CASE WHEN lob_code IS NULL THEN 1 ELSE 0 END)
  FROM silver.contracts GROUP BY entity_id
) q;
