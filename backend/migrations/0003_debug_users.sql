-- Users allowed to see ordering internals (transition graph, consumption
-- sequence) via /debug/*. Granted by hand in SQL; there is no admin UI.
ALTER TABLE users ADD COLUMN is_debug BOOLEAN NOT NULL DEFAULT FALSE;
