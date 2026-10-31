-- Every check for a taken email compares case-insensitively, which the plain index can't serve.
DROP INDEX users_verified_email_idx;
CREATE INDEX users_verified_email_lower_idx ON users (lower(email)) WHERE email_verified;
