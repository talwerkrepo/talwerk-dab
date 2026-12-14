-- Unity Catalog setup for de_dev (Phase 2). Run once in SQL Editor as anoop.admin, on wh-agent-2xs.
-- de_prod has its own script, uc_setup_prod.sql (Phase 3).
-- Replace de-agent@<your-tenant>.onmicrosoft.com with de-agent's user name (four places)
-- and <storage-account> with your ADLS Gen2 storage account name (two places), in SQL Editor only:
-- keep the placeholders in this file, because the repository is public.
-- Needs the storage credential sc_detwin_lake, created in Catalog Explorer from the access connector (runbook Phase 2 step 2).
USE CATALOG de_dev;

-- Landing zone in ADLS Gen2: the external location governs the whole landing container (metastore-level, created once)
CREATE EXTERNAL LOCATION IF NOT EXISTS el_detwin_landing
  URL 'abfss://landing@<storage-account>.dfs.core.windows.net/'
  WITH (STORAGE CREDENTIAL sc_detwin_lake)
  COMMENT 'Talwerk landing container in ADLS Gen2 (synthetic data)';

-- Schemas and the landing volume (one folder per feed). The volume is external: its files live in your storage account.
CREATE SCHEMA IF NOT EXISTS bronze COMMENT 'Talwerk landing files and raw tables, as delivered (synthetic data)';
CREATE SCHEMA IF NOT EXISTS silver COMMENT 'Talwerk typed and cleaned tables (synthetic data)';
CREATE SCHEMA IF NOT EXISTS gold   COMMENT 'Talwerk tables for the twin, the dashboard and the daily check (synthetic data)';
CREATE SCHEMA IF NOT EXISTS ops    COMMENT 'Pipeline event log and run logs';
CREATE EXTERNAL VOLUME IF NOT EXISTS bronze.landing
  LOCATION 'abfss://landing@<storage-account>.dfs.core.windows.net/de_dev'
  COMMENT 'Landing zone in ADLS Gen2: ams_clients, ams_contracts, ams_contract_list, ams_commission_bookings, gl, ref_product_map, ref_insurers';

-- Tags: classify the data where it lives (shown and searchable in Catalog Explorer)
ALTER SCHEMA bronze SET TAGS ('project' = 'talwerk', 'layer' = 'bronze', 'data_class' = 'synthetic');
ALTER SCHEMA silver SET TAGS ('project' = 'talwerk', 'layer' = 'silver', 'data_class' = 'synthetic');
ALTER SCHEMA gold   SET TAGS ('project' = 'talwerk', 'layer' = 'gold',   'data_class' = 'synthetic');

-- Column mask for gold.top_clients: workspace admins see client names, everyone else a stable pseudonym
CREATE OR REPLACE FUNCTION gold.mask_client_name(client_name STRING)
RETURNS STRING
COMMENT 'Shows client names to workspace admins only; others see Client-<6 characters of a hash>'
RETURN CASE WHEN is_member('admins') THEN client_name ELSE concat('Client-', left(sha2(client_name, 256), 6)) END;

-- Least privilege for the twin: it reads gold only (ops is added in Phase 4)
GRANT USE CATALOG ON CATALOG de_dev TO `de-agent@<your-tenant>.onmicrosoft.com`;
GRANT USE SCHEMA, SELECT ON SCHEMA gold TO `de-agent@<your-tenant>.onmicrosoft.com`;
REVOKE ALL PRIVILEGES ON SCHEMA bronze FROM `de-agent@<your-tenant>.onmicrosoft.com`;
REVOKE ALL PRIVILEGES ON SCHEMA silver FROM `de-agent@<your-tenant>.onmicrosoft.com`;
