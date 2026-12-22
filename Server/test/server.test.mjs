import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker from "../src/index.js";
import { makeEnv } from "./local.mjs";

const key = (c) => c.repeat(64);
function client(env = makeEnv(), ip = "1.1.1.1") {
  return async (method, path, body, token) => {
    const response = await worker.fetch(new Request("http://x/v1" + path, {
      method, body: body && JSON.stringify(body),
      headers: { "cf-connecting-ip": ip, ...(token && { authorization: "Bearer " + token }) },
    }), env);
    const text = await response.text();
    return { status: response.status, ...(text ? JSON.parse(text) : {}) };
  };
}

test("sign up, log in and log out", async () => {
  const env = makeEnv(), api = client(env);
  const made = await api("POST", "/signup", { username: "Rose", key: key("a") });
  assert.equal(made.status, 201);
  assert.match(made.recovery_code, /^([A-Z0-9]{5}-){3}[A-Z0-9]{5}$/);
  assert.equal((await api("POST", "/signup", { username: "rose", key: key("b") })).error, "username_taken");
  assert.equal((await api("POST", "/login", { username: "ROSE", key: key("b") })).error, "wrong_login");
  assert.equal((await api("POST", "/login", { username: "nobody", key: key("b") })).error, "wrong_login");
  const login = await api("POST", "/login", { username: "ROSE", key: key("a") });
  assert.equal(login.username, "Rose");
  assert.equal((await api("POST", "/logout", null, login.token)).status, 204);
  assert.equal((await api("GET", "/save", null, login.token)).error, "signed_out");
  assert.equal((await api("GET", "/save", null, made.token)).status, 200);
  const stored = JSON.stringify([env.raw.prepare("SELECT * FROM accounts").all(), env.raw.prepare("SELECT * FROM sessions").all()]);
  for (const secret of [key("a"), made.token, made.recovery_code]) assert.ok(!stored.includes(secret));
});

test("saves are kept per account and never silently overwritten", async () => {
  const api = client();
  const a = await api("POST", "/signup", { username: "aaa", key: key("a") });
  const b = await api("POST", "/signup", { username: "bbb", key: key("b") });
  assert.equal((await api("GET", "/save", null, a.token)).revision, 0);
  assert.equal((await api("PUT", "/save", { base_revision: 0, data: "one" }, a.token)).revision, 1);
  assert.equal((await api("PUT", "/save", { base_revision: 0, data: "other" }, a.token)).error, "newer_save");
  assert.equal((await api("PUT", "/save", { base_revision: 1, data: "two" }, a.token)).revision, 2);
  assert.equal((await api("PUT", "/save", { base_revision: 1, data: "old" }, a.token)).error, "newer_save");
  assert.equal((await api("GET", "/save", null, a.token)).data, "two");
  assert.equal((await api("GET", "/save", null, b.token)).data, "");
  assert.equal((await api("PUT", "/save", { base_revision: 2, data: "x".repeat(1_000_001) }, a.token)).status, 413);
});

test("a recovery code works once and signs out other devices", async () => {
  const api = client();
  const made = await api("POST", "/signup", { username: "rose", key: key("a") });
  const body = { username: "rose", recovery_code: made.recovery_code.toLowerCase().replaceAll("-", " "), new_key: key("c") };
  assert.equal((await api("POST", "/recover", { ...body, recovery_code: "WRONG" })).error, "wrong_recovery");
  const fixed = await api("POST", "/recover", body);
  assert.equal(fixed.status, 200);
  assert.equal((await api("POST", "/recover", body)).error, "wrong_recovery");
  assert.equal((await api("GET", "/save", null, made.token)).error, "signed_out");
  assert.equal((await api("POST", "/login", { username: "rose", key: key("a") })).error, "wrong_login");
  assert.equal((await api("POST", "/login", { username: "rose", key: key("c") })).status, 200);
});

test("guessing is limited, per device", async () => {
  const env = makeEnv(), api = client(env);
  await api("POST", "/signup", { username: "rose", key: key("a") });
  for (let i = 0; i < 30; i++) await api("POST", "/login", { username: "rose", key: key("b") });
  assert.equal((await api("POST", "/login", { username: "rose", key: key("a") })).error, "too_many_attempts");
  assert.equal((await client(env, "2.2.2.2")("POST", "/login", { username: "rose", key: key("a") })).status, 200);
});

test("deleting an account needs the password and removes everything", async () => {
  const env = makeEnv(), api = client(env);
  const made = await api("POST", "/signup", { username: "rose", key: key("a") });
  await api("PUT", "/save", { base_revision: 0, data: "one" }, made.token);
  await api("PUT", "/games/rayman2/save", { base_revision: 0, data: "two" }, made.token);
  await api("POST", "/games/jungle/scores", { board: "1-1", score: 5, time_ms: 5000 }, made.token);
  await api("POST", "/games/fiesta/achievements", { ids: [1] }, made.token);
  assert.equal((await api("POST", "/delete-account", { key: key("b") }, made.token)).error, "wrong_login");
  assert.equal((await api("POST", "/delete-account", { key: key("a") }, made.token)).status, 204);
  for (const table of ["accounts", "sessions", "game_saves", "scores", "achievements"]) assert.equal(env.raw.prepare(`SELECT count(*) n FROM ${table}`).get().n, 0);
});

test("each game keeps its own save in one account", async () => {
  const api = client();
  const { token } = await api("POST", "/signup", { username: "rose", key: key("a") });
  assert.equal((await api("PUT", "/save", { base_revision: 0, data: "mario" }, token)).revision, 1);
  assert.equal((await api("GET", "/games/smb/save", null, token)).data, "mario"); // older versions and newer ones share it
  assert.equal((await api("GET", "/games/jungle/save", null, token)).revision, 0);
  assert.equal((await api("PUT", "/games/jungle/save", { base_revision: 0, data: "rayman" }, token)).revision, 1);
  assert.equal((await api("PUT", "/games/jungle/save", { base_revision: 0, data: "x" }, token)).error, "newer_save");
  assert.equal((await api("GET", "/games/smb/save", null, token)).data, "mario");
  const account = await api("GET", "/account", null, token);
  assert.equal(account.username, "rose");
  assert.deepEqual(account.games.map((g) => g.game), ["jungle", "smb"]);
  assert.equal((await api("GET", "/games/tetris/save", null, token)).status, 404);
  assert.equal((await api("GET", "/games/jungle/save")).error, "signed_out");
});

test("leaderboards keep each player's best and stay apart per game", async () => {
  const api = client();
  const a = await api("POST", "/signup", { username: "aaa", key: key("a") });
  const b = await api("POST", "/signup", { username: "bbb", key: key("b") });
  const run = (who, score, time_ms, game = "jungle") => api("POST", `/games/${game}/scores`, { board: "1-1", score, time_ms }, who.token);
  assert.equal((await run(a, 90, 40000)).best, true);
  assert.equal((await run(a, 80, 10000)).best, false);
  assert.equal((await run(a, 90, 35000)).best, true);
  await run(b, 100, 60000);
  await run(b, 1, 1000, "fiesta");
  const { scores } = await api("GET", "/games/jungle/scores?board=1-1", null, a.token);
  assert.deepEqual(scores, [{ username: "bbb", score: 100, time_ms: 60000 }, { username: "aaa", score: 90, time_ms: 35000 }]);
  assert.equal((await api("GET", "/games/jungle/scores?board=1-1")).error, "signed_out");
  for (const bad of [{ board: "", score: 1, time_ms: 1 }, { board: "1", score: -1, time_ms: 1 }, { board: "1", score: 1.5, time_ms: 1 }, { board: "1", score: 1 }]) {
    assert.equal((await api("POST", "/games/jungle/scores", bad, a.token)).status, 400);
  }
});

test("achievements add up and stay apart per game", async () => {
  const api = client();
  const { token } = await api("POST", "/signup", { username: "rose", key: key("a") });
  const unlock = (game, ids) => api("POST", `/games/${game}/achievements`, { ids }, token);
  assert.deepEqual((await unlock("jungle", [3, 1])).ids, [1, 3]);
  assert.deepEqual((await unlock("jungle", [3, 0])).ids, [0, 1, 3]);
  assert.deepEqual((await unlock("fiesta", [])).ids, []);
  assert.equal((await unlock("jungle", ["1"])).status, 400);
});

test("saves from the first version move over, and a newer one is never replaced by an older one", async () => {
  const env = makeEnv(), api = client(env);
  const { token } = await api("POST", "/signup", { username: "rose", key: key("a") });
  const migrate = readFileSync(new URL("../migrate-1-games.sql", import.meta.url), "utf8");
  env.raw.exec("CREATE TABLE saves (account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE, revision INTEGER, data TEXT, updated_at INTEGER)");
  env.raw.exec("INSERT INTO saves SELECT id, 4, 'old', 1 FROM accounts");
  env.raw.exec(migrate);
  assert.equal((await api("GET", "/save", null, token)).data, "old");
  assert.equal((await api("PUT", "/save", { base_revision: 4, data: "new" }, token)).revision, 5);
  env.raw.exec(migrate);
  assert.equal((await api("GET", "/save", null, token)).data, "new");
  assert.equal((await api("POST", "/delete-account", { key: key("a") }, token)).status, 204);
  assert.equal(env.raw.prepare("SELECT count(*) n FROM saves").get().n, 0);
});

test("bad requests are refused", async () => {
  const api = client();
  assert.equal((await api("POST", "/signup", { username: "a b", key: key("a") })).error, "bad_username");
  assert.equal((await api("POST", "/signup", { username: "rose", key: "short" })).error, "bad_request");
  assert.equal((await api("POST", "/login", null)).error, "bad_request");
  assert.equal((await api("GET", "/constructor")).error, "not_found");
  assert.equal((await api("PUT", "/save", { base_revision: 0, data: "x" }, "bad")).error, "signed_out");
});
