-- Bucktrail / MoneyTracker — S-83n System Memory Schema v1
-- Frozen shared schema for iOS (sqlite3) and Android (SQLiteOpenHelper).
-- Each statement ends with a semicolon. Never place semicolons inside comments.
-- Connection pragmas (PRAGMA foreign_keys = ON, journal_mode = WAL, busy_timeout)
-- are applied by MemoryStore when opening the database.

CREATE TABLE IF NOT EXISTS meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS node (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL,
    key TEXT NOT NULL,
    scope TEXT NOT NULL DEFAULT '',
    label TEXT,
    created_at INTEGER NOT NULL,
    UNIQUE(kind, key, scope)
);

CREATE TABLE IF NOT EXISTS edge (
    id INTEGER PRIMARY KEY,
    from_id INTEGER NOT NULL REFERENCES node(id) ON DELETE CASCADE,
    to_id INTEGER NOT NULL REFERENCES node(id) ON DELETE CASCADE,
    rel TEXT NOT NULL,
    context TEXT NOT NULL DEFAULT '',
    state TEXT NOT NULL,
    confirmations INTEGER NOT NULL DEFAULT 0,
    corrections INTEGER NOT NULL DEFAULT 0,
    contradictions INTEGER NOT NULL DEFAULT 0,
    first_at INTEGER NOT NULL,
    last_at INTEGER NOT NULL,
    origin TEXT NOT NULL,
    revision INTEGER NOT NULL DEFAULT 1,
    payload TEXT,
    UNIQUE(from_id, rel, context, to_id)
);

CREATE INDEX IF NOT EXISTS edge_from ON edge(from_id, rel, state);
CREATE INDEX IF NOT EXISTS edge_to ON edge(to_id, rel, state);
CREATE INDEX IF NOT EXISTS edge_state_last ON edge(state, last_at);

CREATE TABLE IF NOT EXISTS evidence (
    id INTEGER PRIMARY KEY,
    edge_id INTEGER NOT NULL REFERENCES edge(id) ON DELETE CASCADE,
    event_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    at INTEGER NOT NULL,
    void INTEGER NOT NULL DEFAULT 0,
    UNIQUE(edge_id, event_id)
);

CREATE INDEX IF NOT EXISTS evidence_event ON evidence(event_id);
CREATE INDEX IF NOT EXISTS evidence_edge ON evidence(edge_id, void, at);

CREATE TABLE IF NOT EXISTS format_template (
    id INTEGER PRIMARY KEY,
    source_key TEXT NOT NULL,
    title_key TEXT NOT NULL,
    spec TEXT NOT NULL,
    state TEXT NOT NULL,
    confirmations INTEGER NOT NULL DEFAULT 0,
    corrections INTEGER NOT NULL DEFAULT 0,
    last_applied_at INTEGER,
    created_at INTEGER NOT NULL,
    UNIQUE(source_key, title_key, spec)
);

CREATE TABLE IF NOT EXISTS ignore_signature (
    source_key TEXT NOT NULL,
    signature TEXT NOT NULL,
    hits INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    PRIMARY KEY(source_key, signature)
);

CREATE TABLE IF NOT EXISTS history_index (
    counterparty_key TEXT NOT NULL,
    direction TEXT NOT NULL,
    category_id TEXT NOT NULL DEFAULT '',
    account_id TEXT NOT NULL DEFAULT '',
    count INTEGER NOT NULL,
    last_at INTEGER NOT NULL,
    amount_mode_cents INTEGER,
    PRIMARY KEY(counterparty_key, direction, category_id, account_id)
);

CREATE INDEX IF NOT EXISTS history_counterparty ON history_index(counterparty_key, direction);

PRAGMA user_version = 1;
