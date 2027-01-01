-- F02 fast-forward: F02 creates nothing later lessons depend on. This just makes sure FC_BI_WH is in its
-- final state (multi-cluster 1-3, STANDARD), in case you changed it during the Skip Test.
USE ROLE SYSADMIN;
ALTER WAREHOUSE FC_BI_WH SET MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 3 SCALING_POLICY = 'STANDARD';
