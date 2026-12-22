// Runs the Worker on this computer with Node's built-in SQLite standing in for D1. No downloads needed.
// "node Server/test/local.mjs 8788" starts it for the game; the tests import it.
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { DatabaseSync } from "node:sqlite";
import worker from "../src/index.js";
import { listen as listenAsGoogle } from "./google.mjs";

export function makeEnv(file = ":memory:", google = "http://127.0.0.1:1") {
  const db = new DatabaseSync(file);
  db.exec("PRAGMA foreign_keys = ON;" + readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  const prepare = (sql) => {
    let args = [];
    const statement = {
      bind(...values) { args = values; return statement; },
      async first() { return db.prepare(sql).get(...args) ?? null; },
      async all() { return { results: db.prepare(sql).all(...args) }; },
      async run() { return db.prepare(sql).run(...args); },
    };
    return statement;
  };
  return { PEPPER: "local-test-only", GOOGLE_CLIENT_ID: "test-client", GOOGLE_CLIENT_SECRET: "test-secret",
    GOOGLE_OAUTH: google, GOOGLE_SIGN_IN: google + "/sign-in", DB: { prepare, batch: async (list) => { for (const s of list) await s.run(); } }, raw: db };
}

export function listen(port, env = makeEnv()) {
  const server = createServer(async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const body = chunks.length ? Buffer.concat(chunks) : undefined;
    const response = await worker.fetch(new Request(`http://${req.headers.host}${req.url}`, { method: req.method, headers: req.headers, body }), env);
    res.writeHead(response.status, Object.fromEntries(response.headers));
    res.end(Buffer.from(await response.arrayBuffer()));
  });
  return new Promise((done) => server.listen(port, "127.0.0.1", () => done(server)));
}

if (process.argv[1]?.endsWith("local.mjs")) {
  const port = Number(process.argv[2] ?? 8788);
  // A pretend Google sits two hundred ports higher.
  await listenAsGoogle(port + 200);
  await listen(port, makeEnv(":memory:", `http://127.0.0.1:${port + 200}`));
  console.log(`Account server on http://127.0.0.1:${port}`);
}
