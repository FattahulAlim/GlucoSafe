// In-memory SQLite yang meniru antarmuka pool mysql2 (`execute` & `query`),
// supaya controller asli menjalankan SQL aslinya tanpa server MySQL.
const { DatabaseSync } = require('node:sqlite');

// Diturunkan dari database/glucosafe.sql (hanya tabel yang dipakai REST API).
const SCHEMA = `
  PRAGMA foreign_keys = ON;

  CREATE TABLE users (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT NOT NULL,
    email       TEXT NOT NULL UNIQUE,
    password    TEXT NOT NULL,
    photo_url   TEXT DEFAULT NULL,
    fcm_token   TEXT DEFAULT NULL,
    created_at  TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
  );

  CREATE TABLE screening_results (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id       INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at    TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    risk_percent  REAL NOT NULL CHECK (risk_percent BETWEEN 0 AND 100),
    risk_label    TEXT NOT NULL CHECK (risk_label IN ('Rendah','Sedang','Tinggi')),
    sex           INTEGER NOT NULL,
    age           INTEGER NOT NULL,
    height_cm     REAL NOT NULL,
    weight_kg     REAL NOT NULL,
    bmi           REAL NOT NULL,
    high_bp       INTEGER NOT NULL,
    high_chol     INTEGER NOT NULL,
    stroke        INTEGER NOT NULL,
    heart_disease INTEGER NOT NULL,
    diff_walk     INTEGER NOT NULL,
    smoker        INTEGER NOT NULL,
    phys_activity INTEGER NOT NULL,
    fruits        INTEGER NOT NULL,
    veggies       INTEGER NOT NULL,
    gen_hlth      INTEGER NOT NULL,
    ment_hlth     INTEGER NOT NULL,
    phys_hlth     INTEGER NOT NULL
  );

  CREATE TABLE recommendations (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    result_id   INTEGER NOT NULL REFERENCES screening_results(id) ON DELETE CASCADE,
    category    TEXT NOT NULL,
    title       TEXT NOT NULL,
    description TEXT NOT NULL
  );
`;

const READ_QUERY = /^\s*(SELECT|WITH|PRAGMA)\b/i;

function createSqliteDb() {
  const sqlite = new DatabaseSync(':memory:');
  sqlite.exec(SCHEMA);
  const statements = [];

  function run(sql, params = []) {
    statements.push(sql.replace(/\s+/g, ' ').trim());
    const stmt = sqlite.prepare(sql);
    if (READ_QUERY.test(sql)) {
      return [stmt.all(...params), []];
    }
    const info = stmt.run(...params);
    return [{ insertId: Number(info.lastInsertRowid), affectedRows: Number(info.changes) }, undefined];
  }

  // mysql2 `query` mengembangkan `VALUES ?` dengan array of arrays (bulk insert).
  function expandBulkValues(sql, params) {
    if (!/VALUES\s+\?\s*$/i.test(sql) || !Array.isArray(params[0]?.[0])) {
      return { sql, params };
    }
    const rows = params[0];
    const tuple = `(${rows[0].map(() => '?').join(', ')})`;
    return {
      sql: sql.replace(/VALUES\s+\?\s*$/i, `VALUES ${rows.map(() => tuple).join(', ')}`),
      params: rows.flat(),
    };
  }

  return {
    sqlite,
    statements,
    async execute(sql, params = []) {
      return run(sql, params);
    },
    async query(sql, params = []) {
      const expanded = expandBulkValues(sql, params);
      return run(expanded.sql, expanded.params);
    },
    count(table, where = '1 = 1', params = []) {
      return sqlite.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE ${where}`).get(...params).n;
    },
    close() {
      sqlite.close();
    },
  };
}

module.exports = { createSqliteDb };
