-- Unity Catalog setup for de_prod (Phase 3). Run once in SQL Editor as anoop.admin, on wh-agent-2xs.
-- Before you run it: add the container "prod" to your storage account (runbook Phase 3, step 3).
-- Replace <storage-account> (three places) and <prod-sp-application-id> (one place) in SQL Editor only.
-- Keep the placeholders in this file: the repository is public.

-- 1. Storage for the new catalog. This workspace's metastore has no storage of its own,
--    so a new catalog needs a managed location on an external location.
CREATE EXTERNAL LOCATION IF NOT EXISTS el_detwin_prod
  URL 'abfss://prod@<storage-account>.dfs.core.windows.net/'
  WITH (STORAGE CREDENTIAL sc_detwin_lake)
  COMMENT 'Managed storage for the de_prod catalog (synthetic data)';

CREATE CATALOG IF NOT EXISTS de_prod
  MANAGED LOCATION 'abfss://prod@<storage-account>.dfs.core.windows.net/'
  COMMENT 'Talwerk production catalog. Only the prod service principal deploys here (synthetic data)';

USE CATALOG de_prod;

-- 2. Schemas and the landing volume, as in de_dev. The landing files live in the landing container under de_prod/.
CREATE SCHEMA IF NOT EXISTS bronze COMMENT 'Talwerk landing files and raw tables, as delivered (synthetic data)';
CREATE SCHEMA IF NOT EXISTS silver COMMENT 'Talwerk typed and cleaned tables (synthetic data)';
CREATE SCHEMA IF NOT EXISTS gold   COMMENT 'Talwerk tables for the twin, the dashboard and the daily check (synthetic data)';
CREATE SCHEMA IF NOT EXISTS ops    COMMENT 'Pipeline event log and run logs';
CREATE EXTERNAL VOLUME IF NOT EXISTS bronze.landing
  LOCATION 'abfss://landing@<storage-account>.dfs.core.windows.net/de_prod'
  COMMENT 'Landing zone in ADLS Gen2: ams_clients, ams_contracts, ams_contract_list, ams_commission_bookings, gl, ref_product_map, ref_insurers';

-- 3. Tags
ALTER SCHEMA bronze SET TAGS ('project' = 'talwerk', 'layer' = 'bronze', 'data_class' = 'synthetic', 'environment' = 'prod');
ALTER SCHEMA silver SET TAGS ('project' = 'talwerk', 'layer' = 'silver', 'data_class' = 'synthetic', 'environment' = 'prod');
ALTER SCHEMA gold   SET TAGS ('project' = 'talwerk', 'layer' = 'gold',   'data_class' = 'synthetic', 'environment' = 'prod');

-- 4. Column mask for gold.top_clients (the pipeline applies it): workspace admins see names, everyone else a pseudonym
CREATE OR REPLACE FUNCTION gold.mask_client_name(client_name STRING)
RETURNS STRING
COMMENT 'Shows client names to workspace admins only; others see Client-<6 characters of a hash>'
RETURN CASE WHEN is_member('admins') THEN client_name ELSE concat('Client-', left(sha2(client_name, 256), 6)) END;

-- 5. Only the prod service principal writes here. de-agent gets no access to de_prod in Phase 3;
--    Phase 4 adds read access to de_prod.gold and de_prod.ops for the daily check.
GRANT ALL PRIVILEGES ON CATALOG de_prod TO `<prod-sp-application-id>`;

-- Check
SHOW GRANTS ON CATALOG de_prod;
