-- Daily check, run by the talwerk_daily job after the pipeline: logs the latest month and fails the run if it doesn't reconcile.
USE CATALOG IDENTIFIER(:catalog);

CREATE TABLE IF NOT EXISTS ops.recon_check_log (
  checked_at TIMESTAMP,
  entity_id STRING,
  period STRING,
  ams_commission_usd DECIMAL(18,2),
  gl_commission_usd DECIMAL(18,2),
  difference_usd DECIMAL(18,2)
) COMMENT 'One row per partner per run of the daily reconciliation check. Synthetic Talwerk data.';

INSERT INTO ops.recon_check_log
SELECT current_timestamp(), entity_id, period, ams_commission_usd, gl_commission_usd, difference_usd
FROM gold.commission_recon
WHERE period = (SELECT MAX(period) FROM gold.commission_recon);

SELECT CASE WHEN COUNT(*) = 0 THEN 'Latest month reconciles'
            ELSE raise_error(concat('Commission does not reconcile: ',
                 array_join(collect_list(concat(entity_id, ' ', period, ' difference ', CAST(difference_usd AS STRING))), '; ')))
       END AS result
FROM gold.commission_recon
WHERE period = (SELECT MAX(period) FROM gold.commission_recon) AND ABS(difference_usd) > 1;
