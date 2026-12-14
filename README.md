# talwerk-dab

Databricks Asset Bundle for the Talwerk basic POC. All data is synthetic: Talwerk, its partners, clients and insurers are made up.

```
databricks.yml                         bundle, variables, targets dev (de_dev) and prod (de_prod)
resources/talwerk_pipeline.yml         Lakeflow Declarative Pipeline: serverless, triggered, event log in ops
resources/talwerk_job.yml              daily job: refresh the pipeline, then the reconciliation check
resources/*.dashboard.yml              the AI/BI dashboard (its layout is in src/*.lvdash.json)
src/pipeline/bronze.sql                streaming tables over the landing volume; an unexpected column stops the run
src/pipeline/silver.sql                typed tables with data-quality checks; an unknown status or a malformed amount stops the run
src/pipeline/gold.sql                  materialized views for the twin, the dashboard and the daily check
src/sql/recon_check.sql                job task: logs the latest month, fails if it doesn't reconcile
src/sql/uc_setup.sql                   one-off setup of de_dev, run by hand
src/sql/uc_setup_prod.sql              one-off setup of de_prod, run by hand
src/sql/dev_handover.sql               one-off: hands de_dev from a person's deployment to the pipeline
azure-pipelines/pr.yml                 talwerk-pr: the check on every pull request
azure-pipelines/deploy.yml             talwerk-deploy: after a merge, de_dev, then de_prod after approval
azure-pipelines/templates/             steps both pipelines share
```

## How a change reaches production 

1. Every change starts as an Azure Boards work item and lands on a branch, never on main.
2. The pull request description says `Fixes AB#<id>`, which links the work item and closes it on merge.
3. talwerk-pr deploys the branch to de_dev as sp-talwerk-dev and runs talwerk_daily. The pull request can't merge until it passes and has an approval.
4. After the merge, talwerk-deploy updates de_dev, waits for approval on the talwerk-prod environment, then deploys to de_prod as sp-talwerk-prod and runs the job once.

Nobody deploys by hand. The dev principal can't write to de_prod, and only the deploy pipeline, from main, can use the prod service connection.

## Keep out of this public repository

Secrets and tokens, the workspace URL, e-mail addresses, application IDs, and the twin's test answers (tests.csv). The setup scripts keep their placeholders; save a filled-in copy as `<name>.local.sql`, which git ignores.
