CREATE TYPE client_platform AS ENUM ('android', 'web');

ALTER TABLE sessions
    ADD COLUMN client_platform client_platform,
    ADD COLUMN app_version TEXT;
