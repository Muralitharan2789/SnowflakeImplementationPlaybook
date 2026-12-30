/* =====================================================================================
   A LOGIN FOR PROGRAMS (needed only for the Python files that run on YOUR computer)

   Python programs outside Snowflake must prove who they are. We create a separate "service
   user" with its own token, so your personal login is never inside a program.

   SAFETY
     - The token can do only what BREWNEST_SUPPORT can do, and it stops after 7 days.
     - The network policy is attached to this service user only. Your own login does not change.
     - Never save the token in a file. The programs read it from an environment variable.
   ===================================================================================== */
USE ROLE ACCOUNTADMIN;

-- 1. Your public IP address. Use this value in step 2.
SELECT CURRENT_IP_ADDRESS();

-- 2. Replace 203.0.113.10 with your address, then run.
CREATE NETWORK POLICY IF NOT EXISTS BREWNEST_CLIENT_POLICY ALLOWED_IP_LIST = ('203.0.113.10');

CREATE USER IF NOT EXISTS BREWNEST_SVC
  TYPE = SERVICE
  DEFAULT_ROLE = BREWNEST_SUPPORT
  DEFAULT_WAREHOUSE = BREWNEST_WH
  NETWORK_POLICY = BREWNEST_CLIENT_POLICY;
GRANT ROLE BREWNEST_SUPPORT TO USER BREWNEST_SVC;

-- 3. Create the token. It is shown ONE time only. Copy it now.
ALTER USER BREWNEST_SVC ADD PROGRAMMATIC ACCESS TOKEN BREWNEST_PAT
  ROLE_RESTRICTION = 'BREWNEST_SUPPORT'
  DAYS_TO_EXPIRY = 7;

-- 4. Your account address, for the variable SNOWFLAKE_ACCOUNT_URL. Hyphens, not underscores.
SELECT 'https://' || LOWER(REPLACE(CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME(), '_', '-'))
       || '.snowflakecomputing.com' AS SNOWFLAKE_ACCOUNT_URL;

-- 5. On your computer, in the same terminal where you will run Python:
--      PowerShell:  $env:SNOWFLAKE_ACCOUNT_URL = "https://..." ; $env:SNOWFLAKE_PAT = "<token>"
--      Mac/Linux:   export SNOWFLAKE_ACCOUNT_URL="https://..." ; export SNOWFLAKE_PAT="<token>"

-- If the token leaks, remove it at once:
-- ALTER USER BREWNEST_SVC REMOVE PROGRAMMATIC ACCESS TOKEN BREWNEST_PAT;
