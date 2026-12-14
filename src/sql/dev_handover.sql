-- Phase 3, step 5: hand de_dev over to the pipeline. Run once in SQL Editor as anoop.admin, on wh-agent-2xs,
-- after `databricks bundle destroy -t dev` has removed your own dev deployment (job, pipeline and dashboard).
-- Replace <dev-sp-application-id> (one place) in SQL Editor only. Keep the placeholder in this file: the repository is public.
USE CATALOG de_dev;

-- 1. Databricks keeps a deleted pipeline's tables. Drop them so the service principal's pipeline can create its own.
--    The landing files, the landing volume, the mask function, the tags, ops.recon_check_log and de-agent's grants all stay.
DROP TABLE IF EXISTS bronze.ams_clients;
DROP TABLE IF EXISTS bronze.ams_contracts;
DROP TABLE IF EXISTS bronze.ams_contract_list;
DROP TABLE IF EXISTS bronze.ams_commission_bookings;
DROP TABLE IF EXISTS bronze.gl_extract;
DROP MATERIALIZED VIEW IF EXISTS bronze.ref_product_map;
DROP MATERIALIZED VIEW IF EXISTS bronze.ref_insurers;
DROP MATERIALIZED VIEW IF EXISTS silver.clients;
DROP MATERIALIZED VIEW IF EXISTS silver.contracts;
DROP MATERIALIZED VIEW IF EXISTS silver.contract_snapshots;
DROP MATERIALIZED VIEW IF EXISTS silver.commission_bookings;
DROP MATERIALIZED VIEW IF EXISTS silver.gl;
DROP MATERIALIZED VIEW IF EXISTS gold.book_monthly;
DROP MATERIALIZED VIEW IF EXISTS gold.partner_monthly;
DROP MATERIALIZED VIEW IF EXISTS gold.growth_bridge;
DROP MATERIALIZED VIEW IF EXISTS gold.commission_recon;
DROP MATERIALIZED VIEW IF EXISTS gold.pl_monthly;
DROP MATERIALIZED VIEW IF EXISTS gold.top_clients;
DROP MATERIALIZED VIEW IF EXISTS gold.data_quality;
DROP TABLE IF EXISTS ops.talwerk_pipeline_event_log;

-- 2. The dev service principal deploys and runs the pipeline in de_dev. It gets nothing on de_prod.
GRANT ALL PRIVILEGES ON CATALOG de_dev TO `<dev-sp-application-id>`;

-- 3. Check: only ops.recon_check_log should be left as a table.
SELECT table_schema, table_name, table_type
FROM de_dev.information_schema.tables
WHERE table_schema IN ('bronze', 'silver', 'gold', 'ops')
ORDER BY table_schema, table_name;
