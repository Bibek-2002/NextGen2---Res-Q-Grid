import { DatabaseSync } from 'node:sqlite';

export function createD1Mock() {
  const sqlite = new DatabaseSync(':memory:');

  function makeStatement(sql, params = []) {
    const stmt = sqlite.prepare(sql);
    return {
      bind(...args) {
        return makeStatement(sql, args);
      },
      async first(colName) {
        const row = stmt.get(...params);
        if (!row) return null;
        return colName ? row[colName] : row;
      },
      async all() {
        const results = stmt.all(...params);
        return { results, success: true };
      },
      async run() {
        const info = stmt.run(...params);
        return {
          success: true,
          meta: {
            last_row_id: Number(info.lastInsertRowid),
            changes: info.changes,
          },
        };
      },
    };
  }

  return {
    prepare(sql) {
      return makeStatement(sql);
    },
    async exec(sql) {
      sqlite.exec(sql);
      return { count: 1 };
    },
    close() {
      sqlite.close();
    },
  };
}
