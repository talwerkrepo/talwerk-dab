-- Bronze: the landing files as delivered, every column as text.
-- Feeds land in one folder each under /Volumes/<catalog>/bronze/landing/. Streaming tables pick up only new files.
-- Columns are matched to the schema by the file's header. A column the schema doesn't know lands in _rescued_data,
-- and the no_unexpected_columns check then stops the run, so a changed export never loads unnoticed.
-- ${catalog_name} comes from the pipeline configuration in resources/talwerk_pipeline.yml.
USE SCHEMA bronze;

CREATE OR REFRESH STREAMING TABLE ams_clients (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Broker-system client exports of E1 and E2, as delivered. Synthetic Talwerk data.'
AS SELECT *, upper(substr(_metadata.file_name, 1, 2)) AS entity_id, _metadata.file_name AS source_file, current_timestamp() AS ingested_at
FROM STREAM read_files('/Volumes/${catalog_name}/bronze/landing/ams_clients/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'client_no STRING, client_name STRING, legal_form STRING, nace_code STRING, industry STRING, postcode STRING, city STRING, segment STRING, employees STRING, turnover_band STRING, client_since STRING, account_manager STRING, mandate_start STRING, mandate_end STRING, note STRING');

CREATE OR REFRESH STREAMING TABLE ams_contracts (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Broker-system contract master exports of E1 and E2 (as of 30 Nov 2026), as delivered. Synthetic Talwerk data.'
AS SELECT *, upper(substr(_metadata.file_name, 1, 2)) AS entity_id, _metadata.file_name AS source_file, current_timestamp() AS ingested_at
FROM STREAM read_files('/Volumes/${catalog_name}/bronze/landing/ams_contracts/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'contract_no STRING, client_no STRING, client_name STRING, insurer STRING, line_of_business STRING, product STRING, policy_no STRING, start_date STRING, end_date STRING, renewal_day STRING, payment_frequency STRING, rating_basis STRING, rating_value STRING, deductible STRING, annual_net_premium STRING, insurance_tax_rate STRING, remuneration_model STRING, commission_rate_pct STRING, predecessor_contract_no STRING, transferred_on STRING, transfer_type STRING, status STRING, cancellation_date STRING, cancellation_reason STRING, currency STRING');

CREATE OR REFRESH STREAMING TABLE ams_contract_list (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Broker-system month-end contract lists of E1 and E2 (contracts in force), one file per month, as delivered. Synthetic Talwerk data.'
AS SELECT *, upper(substr(_metadata.file_name, 1, 2)) AS entity_id, _metadata.file_name AS source_file, current_timestamp() AS ingested_at
FROM STREAM read_files('/Volumes/${catalog_name}/bronze/landing/ams_contract_list/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'client_no STRING, client_name STRING, contract_no STRING, insurer STRING, line_of_business STRING, product STRING, start_date STRING, end_date STRING, renewal_day STRING, payment_frequency STRING, annual_net_premium STRING, commission_rate_pct STRING, annual_commission STRING, currency STRING, status STRING, cancellation_reason STRING');

CREATE OR REFRESH STREAMING TABLE ams_commission_bookings (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Broker-system commission bookings of E1 and E2 from insurer statements, as delivered. Synthetic Talwerk data.'
AS SELECT *, upper(substr(_metadata.file_name, 1, 2)) AS entity_id, _metadata.file_name AS source_file, current_timestamp() AS ingested_at
FROM STREAM read_files('/Volumes/${catalog_name}/bronze/landing/ams_commission_bookings/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'booking_no STRING, contract_no STRING, client_no STRING, insurer STRING, statement_no STRING, statement_date STRING, booking_period STRING, booking_type STRING, premium STRING, commission STRING, currency STRING');

CREATE OR REFRESH STREAMING TABLE gl_extract (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'GL extract (actuals and 2026 budget) for companies 2100 (E1) and 2200 (E2), as delivered. Synthetic Talwerk data.'
AS SELECT *, _metadata.file_name AS source_file, current_timestamp() AS ingested_at
FROM STREAM read_files('/Volumes/${catalog_name}/bronze/landing/gl/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'company_code STRING, entity_id STRING, period STRING, scenario STRING, account_id STRING, account_name STRING, pl_line STRING, source STRING, consolidation_status STRING, amount_usd STRING');

-- Reference data: re-read in full on every update
CREATE OR REFRESH MATERIALIZED VIEW ref_product_map (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Partner product codes mapped to group lines of business. Synthetic Talwerk data.'
AS SELECT * FROM read_files('/Volumes/${catalog_name}/bronze/landing/ref_product_map/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'entity_id STRING, source_product_code STRING, source_product_name STRING, lob_code STRING, lob_name STRING');

CREATE OR REFRESH MATERIALIZED VIEW ref_insurers (
  CONSTRAINT no_unexpected_columns EXPECT (_rescued_data IS NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Insurer master with the name spellings seen in partner exports. Synthetic Talwerk data.'
AS SELECT * FROM read_files('/Volumes/${catalog_name}/bronze/landing/ref_insurers/', format => 'csv', header => true, rescuedDataColumn => '_rescued_data',
  schema => 'insurer_id STRING, insurer_name STRING, insurer_group STRING, name_variants STRING');
