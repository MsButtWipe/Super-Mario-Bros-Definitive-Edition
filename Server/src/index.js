// Butt Wipe Accounts: one account for every Definitive Edition game. A Cloudflare Worker with a D1 database.
// Docs/BUTT_WIPE_ACCOUNTS.md explains how a game uses it. A game never sends the password itself, only a slow PBKDF2 key made from it.

import { Room } from "./room.js";
export { Room };

const DAY = 86400;
const SESSION_LIFETIME = 180 * DAY;
const MAX_SAVE_BYTES = 1_000_000;
const MAX_SMALL_BYTES = 4_096;
const USERNAME = /^[A-Za-z0-9_-]{3,16}$/;
const KEY = /^[0-9a-f]{64}$/;
const BOARD = /^[A-Za-z0-9_-]{1,32}$/;
// A new game only has to be added here.
const GAMES = new Set(["smb", "smb2", "smb3", "sml", "sml2", "jungle", "fiesta", "rayman2", "adventures", "mini", "ctr", "ctre", "ctrtt"]);

class ApiError extends Error {
  constructor(status, code, extra = {}) {
    super(code);
    Object.assign(this, { status, code, extra });
  }
}

const now = () => Math.floor(Date.now() / 1000);
const hex = (buffer) => [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
const isCount = (value, max) => Number.isSafeInteger(value) && value >= 0 && value <= max;
const randomHex = (bytes) => hex(crypto.getRandomValues(new Uint8Array(bytes)));

function reply(status, body) {
  return new Response(status === 204 ? null : JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}

async function mac(env, ...parts) {
  if (!env.PEPPER) throw new Error("PEPPER secret is not set");
  const text = new TextEncoder();
  const key = await crypto.subtle.importKey("raw", text.encode(env.PEPPER), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return hex(await crypto.subtle.sign("HMAC", key, text.encode(parts.join("\n"))));
}

// Both sides are fixed-length hashes, so every comparison takes the same time.
function sameHash(a, b) {
  let difference = a.length ^ b.length;
  for (let i = 0; i < a.length; i++) difference |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return difference === 0;
}

async function readJson(request, limit) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request.body ?? []) {
    size += chunk.byteLength;
    if (size > limit) throw new ApiError(413, "too_large");
    chunks.push(chunk);
  }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  try {
    const body = JSON.parse(new TextDecoder().decode(bytes));
    if (body && typeof body === "object") return body;
  } catch {}
  throw new ApiError(400, "bad_request");
}

// Counts an attempt and refuses once a bucket is over its limit.
async function limit(env, name, value, max, seconds) {
  const bucket = await mac(env, "attempt", name, value);
  const time = now();
  const row = await env.DB.prepare(
    `INSERT INTO attempts (bucket, count, resets_at) VALUES (?1, 1, ?2)
     ON CONFLICT(bucket) DO UPDATE SET
       count = CASE WHEN resets_at <= ?3 THEN 1 ELSE count + 1 END,
       resets_at = CASE WHEN resets_at <= ?3 THEN ?2 ELSE resets_at END
     RETURNING count, resets_at`,
  ).bind(bucket, time + seconds, time).first();
  if (row.count > max) throw new ApiError(429, "too_many_attempts", { retry_after: row.resets_at - time });
}

function credentials(body, keyName = "key") {
  if (typeof body.username !== "string" || !USERNAME.test(body.username)) throw new ApiError(400, "bad_username");
  if (typeof body[keyName] !== "string" || !KEY.test(body[keyName])) throw new ApiError(400, "bad_request");
  return { username: body.username, usernameKey: body.username.toLowerCase(), key: body[keyName] };
}

function newRecoveryCode() {
  // 20 letters and digits without look-alikes: about 98 bits.
  const letters = "ABCDEFGHJKMNPQRSTVWXYZ23456789".slice(0, 30);
  let code = "";
  while (code.length < 20) {
    const [byte] = crypto.getRandomValues(new Uint8Array(1));
    if (byte < 240) code += letters[byte % 30];
  }
  return code.match(/.{5}/g).join("-");
}
const cleanCode = (code) => String(code ?? "").toUpperCase().replace(/[^A-Z0-9]/g, "");

async function startSession(env, accountId) {
  const token = randomHex(32);
  await env.DB.batch([
    env.DB.prepare("DELETE FROM sessions WHERE expires_at <= ?").bind(now()),
    env.DB.prepare("INSERT INTO sessions (token_hash, account_id, expires_at) VALUES (?, ?, ?)")
      .bind(await mac(env, "session", token), accountId, now() + SESSION_LIFETIME),
  ]);
  return token;
}

async function requireAccount(request, env) {
  const token = (request.headers.get("authorization") ?? "").replace(/^Bearer /, "");
  if (!KEY.test(token)) throw new ApiError(401, "signed_out");
  const tokenHash = await mac(env, "session", token);
  const account = await env.DB.prepare(
    `SELECT accounts.* FROM sessions JOIN accounts ON accounts.id = sessions.account_id
     WHERE token_hash = ? AND expires_at > ?`,
  ).bind(tokenHash, now()).first();
  if (!account) throw new ApiError(401, "signed_out");
  return { account, tokenHash };
}

// Everything one game keeps in an account: /v1/games/<game>/...
const gameRoutes = {
  async "GET save"(request, env, game) {
    const { account } = await requireAccount(request, env);
    const save = await env.DB.prepare("SELECT revision, data, updated_at FROM game_saves WHERE account_id = ? AND game = ?")
      .bind(account.id, game).first();
    return reply(200, { username: account.username, ...(save ?? { revision: 0, data: "", updated_at: 0 }) });
  },

  // Only replaces the revision the game last saw, so two devices can't silently overwrite each other.
  async "PUT save"(request, env, game) {
    const { account } = await requireAccount(request, env);
    await limit(env, "save", `${account.id} ${game}`, 600, 3600);
    const body = await readJson(request, MAX_SAVE_BYTES);
    if (typeof body.data !== "string" || !body.data || !Number.isSafeInteger(body.base_revision) || body.base_revision < 0) {
      throw new ApiError(400, "bad_request");
    }
    const statement = body.base_revision === 0
      ? env.DB.prepare(`INSERT INTO game_saves (account_id, game, revision, data, updated_at) VALUES (?, ?, 1, ?, ?)
          ON CONFLICT(account_id, game) DO NOTHING RETURNING revision`).bind(account.id, game, body.data, now())
      : env.DB.prepare(`UPDATE game_saves SET revision = revision + 1, data = ?, updated_at = ?
          WHERE account_id = ? AND game = ? AND revision = ? RETURNING revision`)
        .bind(body.data, now(), account.id, game, body.base_revision);
    const saved = await statement.first();
    if (!saved) throw new ApiError(409, "newer_save");
    return reply(200, { revision: saved.revision });
  },

  // Keeps the best run for each board: the highest score, then the shortest time.
  async "POST scores"(request, env, game) {
    const { account } = await requireAccount(request, env);
    await limit(env, "score", `${account.id} ${game}`, 600, 3600);
    const { board, score, time_ms } = await readJson(request, MAX_SMALL_BYTES);
    if (typeof board !== "string" || !BOARD.test(board) || !isCount(score, 1e9) || !isCount(time_ms, DAY * 1000)) {
      throw new ApiError(400, "bad_request");
    }
    const better = await env.DB.prepare(
      `INSERT INTO scores (account_id, game, board, score, time_ms, updated_at) VALUES (?, ?, ?, ?, ?, ?)
       ON CONFLICT(account_id, game, board) DO UPDATE SET
         score = excluded.score, time_ms = excluded.time_ms, updated_at = excluded.updated_at
       WHERE excluded.score > scores.score OR (excluded.score = scores.score AND excluded.time_ms < scores.time_ms)
       RETURNING board`,
    ).bind(account.id, game, board, score, time_ms, now()).first();
    return reply(200, { best: Boolean(better) });
  },

  async "GET scores"(request, env, game) {
    await requireAccount(request, env);
    const board = new URL(request.url).searchParams.get("board") ?? "";
    if (!BOARD.test(board)) throw new ApiError(400, "bad_request");
    const { results } = await env.DB.prepare(
      `SELECT username, score, time_ms FROM scores JOIN accounts ON accounts.id = scores.account_id
       WHERE game = ? AND board = ? ORDER BY score DESC, time_ms ASC, scores.updated_at ASC LIMIT 10`,
    ).bind(game, board).all();
    return reply(200, { board, scores: results });
  },

  // Adds these achievements and answers with all of them. An empty list only asks.
  async "POST achievements"(request, env, game) {
    const { account } = await requireAccount(request, env);
    await limit(env, "achievement", `${account.id} ${game}`, 600, 3600);
    const { ids } = await readJson(request, MAX_SMALL_BYTES);
    if (!Array.isArray(ids) || ids.length > 100 || !ids.every((id) => isCount(id, 999))) throw new ApiError(400, "bad_request");
    if (ids.length) {
      await env.DB.batch(ids.map((id) => env.DB.prepare(
        "INSERT INTO achievements (account_id, game, achievement, unlocked_at) VALUES (?, ?, ?, ?) ON CONFLICT DO NOTHING",
      ).bind(account.id, game, id, now())));
    }
    const { results } = await env.DB.prepare(
      "SELECT achievement FROM achievements WHERE account_id = ? AND game = ? ORDER BY achievement",
    ).bind(account.id, game).all();
    return reply(200, { ids: results.map((row) => row.achievement) });
  },
};

const routes = {
  async "POST /v1/signup"(request, env, ip) {
    const { username, usernameKey, key } = credentials(await readJson(request, MAX_SMALL_BYTES));
    await limit(env, "signup-ip", ip, 10, 3600);
    const id = crypto.randomUUID();
    const salt = randomHex(16);
    const recoveryCode = newRecoveryCode();
    const created = await env.DB.prepare(
      `INSERT INTO accounts (id, username, username_key, salt, password_hash, recovery_hash, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(username_key) DO NOTHING RETURNING id`,
    ).bind(id, username, usernameKey, salt, await mac(env, "password", salt, key),
      await mac(env, "recovery", salt, cleanCode(recoveryCode)), now()).first();
    if (!created) throw new ApiError(409, "username_taken");
    return reply(201, { username, token: await startSession(env, id), recovery_code: recoveryCode });
  },

  async "POST /v1/login"(request, env, ip) {
    const { usernameKey, key } = credentials(await readJson(request, MAX_SMALL_BYTES));
    await limit(env, "login-ip", ip, 30, 900);
    await limit(env, "login-name", usernameKey, 60, 900);
    const account = await env.DB.prepare("SELECT * FROM accounts WHERE username_key = ?").bind(usernameKey).first();
    const hash = await mac(env, "password", account?.salt ?? "none", key);
    if (!account || !sameHash(hash, account.password_hash)) throw new ApiError(401, "wrong_login");
    return reply(200, { username: account.username, token: await startSession(env, account.id) });
  },

  async "POST /v1/recover"(request, env, ip) {
    const body = await readJson(request, MAX_SMALL_BYTES);
    const { usernameKey, key } = credentials(body, "new_key");
    await limit(env, "recover-ip", ip, 10, 3600);
    await limit(env, "recover-name", usernameKey, 20, 3600);
    const account = await env.DB.prepare("SELECT * FROM accounts WHERE username_key = ?").bind(usernameKey).first();
    const hash = await mac(env, "recovery", account?.salt ?? "none", cleanCode(body.recovery_code));
    if (!account || !sameHash(hash, account.recovery_hash)) throw new ApiError(401, "wrong_recovery");
    const salt = randomHex(16);
    const recoveryCode = newRecoveryCode();
    // The old code is part of the condition, so it can only ever be used once.
    const changed = await env.DB.prepare(
      "UPDATE accounts SET salt = ?, password_hash = ?, recovery_hash = ? WHERE id = ? AND recovery_hash = ? RETURNING id",
    ).bind(salt, await mac(env, "password", salt, key), await mac(env, "recovery", salt, cleanCode(recoveryCode)),
      account.id, account.recovery_hash).first();
    if (!changed) throw new ApiError(401, "wrong_recovery");
    await env.DB.prepare("DELETE FROM sessions WHERE account_id = ?").bind(account.id).run();
    return reply(200, { username: account.username, token: await startSession(env, account.id), recovery_code: recoveryCode });
  },

  async "POST /v1/logout"(request, env) {
    const { tokenHash } = await requireAccount(request, env);
    await env.DB.prepare("DELETE FROM sessions WHERE token_hash = ?").bind(tokenHash).run();
    return reply(204);
  },

  // Which games this account has something in.
  async "GET /v1/account"(request, env) {
    const { account } = await requireAccount(request, env);
    const { results } = await env.DB.prepare(
      `SELECT game, MAX(updated_at) AS updated_at FROM (
         SELECT game, updated_at FROM game_saves WHERE account_id = ?1
         UNION ALL SELECT game, updated_at FROM scores WHERE account_id = ?1
         UNION ALL SELECT game, unlocked_at FROM achievements WHERE account_id = ?1
       ) GROUP BY game ORDER BY game`,
    ).bind(account.id).all();
    return reply(200, { username: account.username, games: results });
  },

  // Versions from before other games joined only know this address.
  "GET /v1/save": (request, env) => gameRoutes["GET save"](request, env, "smb"),
  "PUT /v1/save": (request, env) => gameRoutes["PUT save"](request, env, "smb"),

  async "POST /v1/delete-account"(request, env) {
    const { account } = await requireAccount(request, env);
    await limit(env, "delete", account.id, 10, 3600);
    const body = await readJson(request, MAX_SMALL_BYTES);
    if (!KEY.test(body.key ?? "") || !sameHash(await mac(env, "password", account.salt, body.key), account.password_hash)) {
      throw new ApiError(401, "wrong_login");
    }
    // The account's data in every game goes with it.
    await env.DB.batch(["sessions", "game_saves", "scores", "achievements"].map((table) => env.DB.prepare(`DELETE FROM ${table} WHERE account_id = ?`).bind(account.id))
      .concat(env.DB.prepare("DELETE FROM accounts WHERE id = ?").bind(account.id)));
    return reply(204);
  },
};

// Room codes leave out vowels and look-alikes, so they never spell a word and are easy to read out.
const ROOM_LETTERS = "BCDFGHJKLMNPQRSTVWXZ";
const ROOM_CODE = /^[BCDFGHJKLMNPQRSTVWXZ]{5}$/;

function newRoomCode() {
  let code = "";
  while (code.length < 5) {
    const [byte] = crypto.getRandomValues(new Uint8Array(1));
    if (byte < 240) code += ROOM_LETTERS[byte % 20];
  }
  return code;
}

// Playing online needs no account: whoever has the code can join. See room.js.
async function makeRoom(request, env, game, ip) {
  await limit(env, "room", ip, 30, 3600);
  for (let attempt = 0; attempt < 5; attempt++) {
    const room = newRoomCode();
    const made = await env.ROOMS.get(env.ROOMS.idFromName(`${game}:${room}`)).fetch("https://room/create", { method: "POST" });
    if (made.status === 201) return reply(201, { room });
  }
  throw new ApiError(503, "server_error");
}

async function joinRoom(request, env, game, room, ip) {
  await limit(env, "join", ip, 120, 600);
  // A refused connection can't tell a game why, so it first asks without connecting.
  const wantsIn = request.headers.get("upgrade")?.toLowerCase() === "websocket";
  if (!ROOM_CODE.test(room)) throw new ApiError(404, "no_room");
  const answer = await env.ROOMS.get(env.ROOMS.idFromName(`${game}:${room}`)).fetch(new Request(wantsIn ? "https://room/join" : "https://room/check", request));
  if (answer.status === 404) throw new ApiError(404, "no_room");
  if (answer.status === 409) throw new ApiError(409, "room_full");
  return wantsIn ? answer : reply(200, { room });
}

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    const route = `${request.method} ${pathname}`;
    try {
      const [, game, thing] = pathname.match(/^\/v1\/games\/([a-z0-9]+)\/([a-z]+)$/) ?? [];
      const gameRoute = `${request.method} ${thing}`;
      if (GAMES.has(game) && Object.hasOwn(gameRoutes, gameRoute)) return await gameRoutes[gameRoute](request, env, game);
      const ip = request.headers.get("cf-connecting-ip") ?? "unknown";
      const [, roomGame, , room] = pathname.match(/^\/v1\/games\/([a-z0-9]+)\/rooms(\/([A-Z]{1,8}))?$/) ?? [];
      if (GAMES.has(roomGame) && request.method === "POST" && !room) return await makeRoom(request, env, roomGame, ip);
      if (GAMES.has(roomGame) && request.method === "GET" && room) return await joinRoom(request, env, roomGame, room, ip);
      if (!Object.hasOwn(routes, route)) throw new ApiError(404, "not_found");
      return await routes[route](request, env, ip);
    } catch (error) {
      if (error instanceof ApiError) return reply(error.status, { error: error.code, ...error.extra });
      console.error(JSON.stringify({ message: "request failed", route, error: String(error?.stack ?? error) }));
      return reply(500, { error: "server_error" });
    }
  },
};
