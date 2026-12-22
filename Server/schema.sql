-- Butt Wipe Accounts: one account for every game, with separate data in each.
CREATE TABLE IF NOT EXISTS accounts (
  id TEXT PRIMARY KEY,
  username TEXT NOT NULL,
  username_key TEXT NOT NULL UNIQUE, -- lower case, so "Rose" and "rose" can't both exist
  salt TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  recovery_hash TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_by_account ON sessions(account_id);
CREATE TABLE IF NOT EXISTS game_saves (
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  game TEXT NOT NULL,
  revision INTEGER NOT NULL,
  data TEXT NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (account_id, game)
);
CREATE TABLE IF NOT EXISTS scores (
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  game TEXT NOT NULL,
  board TEXT NOT NULL,
  score INTEGER NOT NULL,   -- higher is better
  time_ms INTEGER NOT NULL, -- lower is better, when the score is the same
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (account_id, game, board)
);
CREATE INDEX IF NOT EXISTS scores_by_board ON scores(game, board, score DESC, time_ms);
CREATE TABLE IF NOT EXISTS achievements (
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  game TEXT NOT NULL,
  achievement INTEGER NOT NULL,
  unlocked_at INTEGER NOT NULL,
  PRIMARY KEY (account_id, game, achievement)
);
CREATE TABLE IF NOT EXISTS attempts (
  bucket TEXT PRIMARY KEY,
  count INTEGER NOT NULL,
  resets_at INTEGER NOT NULL
);
-- A note that the player has imported their own copy of a game. The copy itself is never stored here.
CREATE TABLE IF NOT EXISTS imports (
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  game TEXT NOT NULL,
  imported_at INTEGER NOT NULL,
  PRIMARY KEY (account_id, game)
);
CREATE TABLE IF NOT EXISTS drive_links (
  account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
  permission TEXT NOT NULL, -- Google's refresh token, encrypted
  linked_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS drive_requests (
  state_hash TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL
);
