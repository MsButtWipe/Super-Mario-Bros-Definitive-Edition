-- Once, for the server from when accounts were only for Super Mario Bros. Run it after schema.sql, and again after
-- deploying, to bring over anything saved in between. The old table is left alone, and empties itself with its accounts.
INSERT INTO game_saves (account_id, game, revision, data, updated_at)
  SELECT account_id, 'smb', revision, data, updated_at FROM saves WHERE true
  ON CONFLICT(account_id, game) DO UPDATE SET revision = excluded.revision, data = excluded.data, updated_at = excluded.updated_at
  WHERE excluded.revision > game_saves.revision;
