-- Merging a guest used to log upserts for its deleted baskets and shops, so clients
-- kept showing them. Ends every log whose last word on an entity contradicts the tables.
INSERT INTO sync_changes (user_id, command_id, entity_type, entity_id, operation, version, snapshot)
SELECT latest.user_id, gen_random_uuid(), latest.entity_type, latest.entity_id, 'delete',
       COALESCE(b.version, s.version, latest.version), 'null'::JSONB
FROM (
    SELECT DISTINCT ON (user_id, entity_id) user_id, entity_type, entity_id, operation, version, cursor
    FROM sync_changes
    ORDER BY user_id, entity_id, cursor DESC
) latest
LEFT JOIN baskets b ON latest.entity_type = 'basket' AND b.id = latest.entity_id
LEFT JOIN shops s ON latest.entity_type = 'shop' AND s.id = latest.entity_id
WHERE latest.operation = 'upsert'
  AND (
      COALESCE(b.deleted_at, s.deleted_at) IS NOT NULL
      OR (latest.entity_type = 'basket' AND NOT EXISTS (
          SELECT 1 FROM basket_members m
          WHERE m.basket_id = latest.entity_id AND m.user_id = latest.user_id))
      OR (latest.entity_type = 'shop' AND NOT EXISTS (
          SELECT 1 FROM shop_members m
          WHERE m.shop_id = latest.entity_id AND m.user_id = latest.user_id))
  )
ORDER BY latest.cursor;
