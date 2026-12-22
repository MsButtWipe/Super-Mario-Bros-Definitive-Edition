import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker from "../src/index.js";
import { listen, makeEnv } from "./local.mjs";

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

// --- Online rooms, over real connections ---

async function withRooms(run) {
  const env = makeEnv(), server = await listen(0, env);
  const base = `127.0.0.1:${server.address().port}/v1/games/`;
  const open = [];
  const create = async (game = "smb") => (await (await fetch(`http://${base}${game}/rooms`, { method: "POST" })).json()).room;
  const join = (room, name, game = "smb") => new Promise((done, refused) => {
    const socket = new WebSocket(`ws://${base}${game}/rooms/${room}`), got = [], waiting = [];
    open.push(socket);
    socket.onopen = () => { if (name !== undefined) socket.send(JSON.stringify({ t: "hello", name })); done(player); };
    socket.onerror = () => refused(new Error("refused"));
    socket.onmessage = ({ data }) => { const m = data === "pong" ? { t: "pong" } : JSON.parse(data); (waiting.shift() ?? ((x) => got.push(x)))(m); };
    const closed = new Promise((end) => { socket.onclose = ({ code }) => end(code); });
    const player = {
      socket, got, closed, say: (m) => socket.send(typeof m === "string" ? m : JSON.stringify(m)),
      next: () => got.length ? Promise.resolve(got.shift()) : new Promise((r) => waiting.push(r)),
    };
  });
  try { await run({ env, create, join, base }); } finally {
    for (const socket of open) socket.close();
    server.closeAllConnections(); server.close();
  }
}

test("players in a room see each other come, move, talk and go", () => withRooms(async ({ create, join }) => {
  const room = await create();
  assert.match(room, /^[BCDFGHJKLMNPQRSTVWXZ]{5}$/);
  const a = await join(room, "Rose");
  assert.deepEqual(await a.next(), { t: "welcome", id: 1, players: [] });
  const b = await join(room, "  Lu\u0007igi with a very long name ");
  assert.deepEqual(await b.next(), { t: "welcome", id: 2, players: [{ id: 1, name: "Rose" }] });
  assert.deepEqual(await a.next(), { t: "join", id: 2, name: "Luigi with a ver" });
  a.say({ t: "p", d: { x: 5 } });
  assert.deepEqual(await b.next(), { t: "p", id: 1, d: { x: 5 } });
  b.say({ t: "say", text: " hello " });
  assert.deepEqual(await a.next(), { t: "say", id: 2, text: "hello" });
  assert.deepEqual(await b.next(), { t: "say", id: 2, text: "hello" });
  a.say("ping");
  assert.deepEqual(await a.next(), { t: "pong" });
  a.socket.close();
  assert.deepEqual(await b.next(), { t: "leave", id: 1 });
  const c = await join(room, "Toad");
  assert.equal((await c.next()).id, 1, "a free number is used again");
}));

test("rooms refuse wrong codes, other games, a ninth player and bad messages", () => withRooms(async ({ create, join, base }) => {
  const room = await create();
  await assert.rejects(join("BBBBB", "x"));
  await assert.rejects(join(room, "x", "smb2"));
  assert.equal((await fetch(`http://${base}smb/rooms/${room}`)).status, 200);
  assert.equal((await (await fetch(`http://${base}smb/rooms/BBBBB`)).json()).error, "no_room");
  assert.equal((await fetch(`http://${base}nothing/rooms`, { method: "POST" })).status, 404);
  const players = [];
  for (let i = 0; i < 8; i++) players.push(await join(room, "p" + i));
  await assert.rejects(join(room, "ninth"));
  assert.equal((await (await fetch(`http://${base}smb/rooms/${room}`)).json()).error, "room_full");
  players[0].say("not json");
  assert.equal(await players[0].closed, 1008);
  players[1].say({ t: "say", text: "x".repeat(2000) });
  assert.equal(await players[1].closed, 1008);
  for (let i = 0; i < 60; i++) players[2].say({ t: "p", d: {} });
  assert.equal(await players[2].closed, 1008);
  const silent = await join(room);
  silent.say({ t: "say", text: "I never said hello" });
  await new Promise((r) => setTimeout(r, 50));
  assert.ok(!players[3].got.some((m) => m.t === "say"));
}));

test("silent players are let go, and an empty room is forgotten", () => withRooms(async ({ env, create, join }) => {
  const code = await create(), room = env.ROOMS.raw.get("smb:" + code);
  const a = await join(code, "a"), b = await join(code, "b");
  await a.next(); await a.next(); await b.next();
  a.say("ping"); await a.next();
  const real = Date.now;
  Date.now = () => real() + 39_000;
  for (const socket of room.sockets()) if (socket.deserializeAttachment().id === 2) socket.serializeAttachment({ id: 2, name: "b", since: real() - 10_000 });
  await room.alarm();
  Date.now = real;
  assert.equal(await b.closed, 1001);
  assert.deepEqual(await a.next(), { t: "leave", id: 2 });
  a.socket.close(); await a.closed;
  await new Promise((r) => setTimeout(r, 30));
  await room.alarm();
  await assert.rejects(join(code, "late"));
}));
