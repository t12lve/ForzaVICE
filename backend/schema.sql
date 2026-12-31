-- ForzaVICE Online Leaderboard D1 Schema (Western Europe / WEUR)
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS players (
  player_id     TEXT PRIMARY KEY,
  secret_hash   TEXT NOT NULL,
  display_name  TEXT NOT NULL,
  name_lower    TEXT NOT NULL UNIQUE,
  opted_in      INTEGER NOT NULL DEFAULT 1,
  consent_ver   TEXT NOT NULL,
  consent_at    INTEGER NOT NULL,
  mod_version   TEXT NOT NULL,
  banned        INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL,
  last_seen_at  INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS season_scores (
  season_id     TEXT NOT NULL,
  player_id     TEXT NOT NULL REFERENCES players(player_id) ON DELETE CASCADE,
  total_banked  INTEGER NOT NULL,
  best_chain    INTEGER NOT NULL,
  best_drift    INTEGER NOT NULL DEFAULT 0,
  best_jump_m   REAL NOT NULL DEFAULT 0,
  max_kmh       REAL NOT NULL DEFAULT 0,
  last_seq      INTEGER NOT NULL DEFAULT 0,
  last_skills   INTEGER NOT NULL DEFAULT 0,
  sig_ok        INTEGER NOT NULL DEFAULT 0,
  flagged       INTEGER NOT NULL DEFAULT 0,
  flag_reason   TEXT,
  submitted_at  INTEGER NOT NULL,
  PRIMARY KEY (season_id, player_id)
);

CREATE INDEX IF NOT EXISTS idx_season_total
  ON season_scores (season_id, total_banked DESC, best_chain DESC)
  WHERE flagged = 0;

CREATE INDEX IF NOT EXISTS idx_season_chain
  ON season_scores (season_id, best_chain DESC, total_banked DESC)
  WHERE flagged = 0;

CREATE TABLE IF NOT EXISTS season_archives (
  season_id     TEXT NOT NULL,
  board_kind    TEXT NOT NULL,
  rank          INTEGER NOT NULL,
  player_id     TEXT,
  display_name  TEXT NOT NULL,
  score         INTEGER NOT NULL,
  archived_at   INTEGER NOT NULL,
  PRIMARY KEY (season_id, board_kind, rank)
);

CREATE TABLE IF NOT EXISTS contact_messages (
  id            TEXT PRIMARY KEY,
  category      TEXT NOT NULL,
  subject       TEXT NOT NULL,
  reply_email   TEXT,
  player_id     TEXT,
  message       TEXT NOT NULL,
  email_sent    INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL
);
