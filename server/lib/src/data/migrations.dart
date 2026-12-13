/// Database schema steps. Append new steps; never change applied ones.
const migrations = <String>[
  // 1: households, devices, invites, records.
  '''
  CREATE TABLE server_secrets (
    id integer PRIMARY KEY CHECK (id = 1),
    prelogin_secret bytea NOT NULL
  );

  CREATE TABLE households (
    id text PRIMARY KEY,
    username text NOT NULL UNIQUE,
    auth_hash bytea NOT NULL,
    salt text NOT NULL,
    kdf jsonb NOT NULL,
    wrapped_data_key text NOT NULL,
    change_seq bigint NOT NULL DEFAULT 0,
    failed_logins integer NOT NULL DEFAULT 0,
    locked_until timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
  );

  CREATE TABLE devices (
    id text PRIMARY KEY,
    household_id text NOT NULL REFERENCES households ON DELETE CASCADE,
    token_hash bytea NOT NULL UNIQUE,
    name text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    last_seen timestamptz NOT NULL DEFAULT now()
  );
  CREATE INDEX devices_by_household ON devices (household_id);

  CREATE TABLE invites (
    code_hash bytea PRIMARY KEY,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    used_by text REFERENCES households ON DELETE SET NULL,
    used_at timestamptz
  );

  -- One row per synchronized record; fields holds {name: {v, t}}.
  -- seq is the household change number of the last change.
  CREATE TABLE records (
    household_id text NOT NULL REFERENCES households ON DELETE CASCADE,
    entity text NOT NULL,
    id text NOT NULL,
    fields jsonb NOT NULL,
    seq bigint NOT NULL,
    PRIMARY KEY (household_id, entity, id)
  );
  CREATE INDEX records_by_seq ON records (household_id, seq);
  ''',
];
