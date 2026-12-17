-- The official PostgreSQL image runs this only on an empty data volume.
\set ON_ERROR_STOP on
\getenv app_password ENCAMPMENT_MANAGER_DATABASE_PASSWORD
CREATE ROLE encampment_manager LOGIN PASSWORD :'app_password';
\unset app_password

CREATE DATABASE encampment_manager_production OWNER encampment_manager;
CREATE DATABASE encampment_manager_production_cache OWNER encampment_manager;
CREATE DATABASE encampment_manager_production_queue OWNER encampment_manager;
CREATE DATABASE encampment_manager_production_cable OWNER encampment_manager;
