// Butt Wipe Accounts: one account for every Definitive Edition game. A Cloudflare Worker with a D1 database.
// Docs/BUTT_WIPE_ACCOUNTS.md explains how a game uses it. A game never sends the password itself, only a slow PBKDF2 key made from it.

const DAY = 86400;
const SESSION_LIFETIME = 180 * DAY;
const MAX_SAVE_BYTES = 1_000_000;
const MAX_SMALL_BYTES = 4_096;
const USERNAME = /^[A-Za-z0-9_-]{3,16}$/;
const KEY = /^[0-9a-f]{64}$/;
const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file"; // only files that the games made themselves
const BOARD = /^[A-Za-z0-9_-]{1,32}$/;
// A new game only has to be added here.
const GAMES = new Set(["smb", "smw", "smb2", "smb3", "sml", "sml2", "jungle", "fiesta", "rayman2", "adventures", "mini", "ctr", "ctre", "ctrtt"]);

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

// --- The player's own Google Drive ---
// The server only keeps Google's permission, encrypted. The games talk to the drive directly: game files never come here.

const toBase64 = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes)));
const fromBase64 = (text) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0));

async function driveKey(env) {
  const bytes = (await mac(env, "drive-permission-key")).match(/../g).map((pair) => parseInt(pair, 16));
  return crypto.subtle.importKey("raw", new Uint8Array(bytes), "AES-GCM", false, ["encrypt", "decrypt"]);
}

// Tied to its account, so a permission copied to another account's row can't be read.
async function encryptPermission(env, accountId, text) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const additionalData = new TextEncoder().encode(accountId);
  const sealed = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData }, await driveKey(env), new TextEncoder().encode(text));
  return `${toBase64(iv)}.${toBase64(sealed)}`;
}

async function decryptPermission(env, accountId, stored) {
  const [iv, sealed] = stored.split(".").map(fromBase64);
  const additionalData = new TextEncoder().encode(accountId);
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: "AES-GCM", iv, additionalData }, await driveKey(env), sealed));
}

async function askGoogle(env, path, fields) {
  try {
    const response = await fetch((env.GOOGLE_OAUTH ?? "https://oauth2.googleapis.com") + path, { method: "POST", body: new URLSearchParams(fields) });
    return { ok: response.ok, ...(await response.json().catch(() => ({}))) };
  } catch {
    return { ok: false };
  }
}

const googleClient = (env) => ({ client_id: env.GOOGLE_CLIENT_ID, client_secret: env.GOOGLE_CLIENT_SECRET });
const driveReady = (env) => Boolean(env.GOOGLE_CLIENT_ID && env.GOOGLE_CLIENT_SECRET);
const callbackAddress = (request) => new URL("/v1/drive/callback", request.url).href;

const isDriveLinked = async (env, accountId) =>
  Boolean(await env.DB.prepare("SELECT 1 AS linked FROM drive_links WHERE account_id = ?").bind(accountId).first());

async function unlinkDrive(env, accountId) {
  const link = await env.DB.prepare("DELETE FROM drive_links WHERE account_id = ? RETURNING permission").bind(accountId).first();
  await env.DB.prepare("DELETE FROM drive_requests WHERE account_id = ?").bind(accountId).run();
  // Google forgets the permission too. The link is gone from here even if Google can't be reached.
  if (link) await askGoogle(env, "/revoke", { token: await decryptPermission(env, accountId, link.permission).catch(() => "") });
}

const escapeHtml = (text) => String(text).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

function page(status, title, text, button = null) {
  const link = button ? `<p><a href="${escapeHtml(button.url)}">${escapeHtml(button.text)}</a></p>` : "";
  return new Response(`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Butt Wipe Accounts</title><style>body{font:18px/1.5 system-ui,sans-serif;max-width:32em;margin:15vh auto;padding:0 1em;background:#181425;color:#fff}
a{display:inline-block;background:#e43b44;color:#fff;padding:.6em 1.2em;border-radius:.4em;text-decoration:none}</style>
<h1>${escapeHtml(title)}</h1>${[text].flat().map((part) => `<p>${escapeHtml(part)}</p>`).join("")}${link}</html>`, {
    status,
    headers: {
      "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "referrer-policy": "no-referrer", "x-frame-options": "DENY",
      "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'",
    },
  });
}

async function importNote(env, account, game) {
  const note = await env.DB.prepare("SELECT 1 AS imported FROM imports WHERE account_id = ? AND game = ?").bind(account.id, game).first();
  return {
    imported: Boolean(note),
    drive_available: driveReady(env),
    drive_linked: await isDriveLinked(env, account.id),
    // The same on each of the player's devices, so they can recognise each other on the same Wi-Fi. A new password changes it.
    pair_key: await mac(env, "pair", account.id, account.salt, game),
  };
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

  // Whether the player has imported their own copy of the game on any device. Only this note, never the copy.
  async "GET import"(request, env, game) {
    const { account } = await requireAccount(request, env);
    return reply(200, await importNote(env, account, game));
  },

  async "POST import"(request, env, game) {
    const { account } = await requireAccount(request, env);
    await env.DB.prepare("INSERT INTO imports (account_id, game, imported_at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING")
      .bind(account.id, game, now()).run();
    return reply(200, await importNote(env, account, game));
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

const HOME = [
  "The Definitive Editions are free fan-made versions of classic games. Butt Wipe Accounts is one account for all of them. It keeps your saves, settings, best scores and achievements, so you can continue on another device.",
  "You can also link your Google Drive. The game then keeps a copy of your own import there, so signing in is enough to play on a new device.",
  "They aren't made or supported by the companies behind the original games.",
  "Questions: msbuttwipe@googlegroups.com",
];
const PRIVACY = [
  "Your account: the server keeps your username, scrambled versions of your password and recovery code, and when you made the account. It doesn't ask for your name or email address.",
  "Your games: it keeps your saves, settings, best scores, achievements, and a note of which games you have imported. Other signed-in players can see your username and scores on the leaderboards. Game files never pass through the server.",
  "Google Drive: linking it is optional. The games can only see files they made themselves in your Drive, never your other files. They use this only to save a copy of your own import and of mods and levels you added yourself, and to bring them back on another device. The server keeps Google's permission encrypted, and the game talks to Google Drive directly. This data isn't sold, used for ads, or shared with anyone.",
  "Unlinking: choose Unlink Google Drive in the game at any time, and the server deletes the permission. You can also remove Definitive Editions in your Google Account. The copy stays in your Drive until you delete it.",
  "Your internet address: the server uses it to stop people guessing passwords, and only keeps it in scrambled form. Cloudflare runs the server and handles each request, including your internet address.",
  "Deleting your account in the game deletes your username, saves, settings, scores, achievements, import notes and Google Drive permission from the server.",
  "Questions: msbuttwipe@googlegroups.com",
];

const routes = {
  // Google asks for these two before players can link their drives.
  "GET /": () => page(200, "Definitive Editions", HOME, { url: "/privacy", text: "Privacy" }),
  "GET /privacy": () => page(200, "Privacy", PRIVACY),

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

  async "GET /v1/drive"(request, env) {
    const { account } = await requireAccount(request, env);
    return reply(200, { available: driveReady(env), linked: await isDriveLinked(env, account.id) });
  },

  // Answers with a page for the game to open in the browser. It works once, for ten minutes.
  async "POST /v1/drive/link"(request, env) {
    const { account } = await requireAccount(request, env);
    if (!driveReady(env)) throw new ApiError(503, "drive_unavailable");
    await limit(env, "drive-link", account.id, 20, 3600);
    const state = randomHex(32);
    await env.DB.batch([
      env.DB.prepare("DELETE FROM drive_requests WHERE account_id = ? OR expires_at <= ?").bind(account.id, now()),
      env.DB.prepare("INSERT INTO drive_requests (state_hash, account_id, expires_at) VALUES (?, ?, ?)")
        .bind(await mac(env, "drive-request", state), account.id, now() + 600),
    ]);
    return reply(200, { url: new URL(`/v1/drive/start?state=${state}`, request.url).href });
  },

  // Names the account first, so nobody links their drive to someone else's account by following a link.
  async "GET /v1/drive/start"(request, env) {
    const state = new URL(request.url).searchParams.get("state") ?? "";
    const asked = await env.DB.prepare(
      `SELECT username FROM drive_requests JOIN accounts ON accounts.id = drive_requests.account_id WHERE state_hash = ? AND expires_at > ?`,
    ).bind(await mac(env, "drive-request", state), now()).first();
    if (!asked) return page(410, "This link has expired", "Go back to the game and choose Link Google Drive again.");
    const google = new URL(env.GOOGLE_SIGN_IN ?? "https://accounts.google.com/o/oauth2/v2/auth");
    google.search = new URLSearchParams({
      client_id: env.GOOGLE_CLIENT_ID, redirect_uri: callbackAddress(request), response_type: "code", scope: DRIVE_SCOPE,
      access_type: "offline", prompt: "consent", state,
    });
    return page(200, `Link Google Drive to ${asked.username}?`,
      `The account "${asked.username}" will be able to keep a copy of the player's own game import in your Google Drive. The games only see files they made themselves. Only continue if this is your account and you just asked for this in the game.`,
      { url: google.href, text: "Continue to Google" });
  },

  async "GET /v1/drive/callback"(request, env) {
    const answer = new URL(request.url).searchParams;
    const asked = await env.DB.prepare("DELETE FROM drive_requests WHERE state_hash = ? AND expires_at > ? RETURNING account_id")
      .bind(await mac(env, "drive-request", answer.get("state") ?? ""), now()).first();
    if (!asked) return page(410, "This link has expired", "Go back to the game and choose Link Google Drive again.");
    const again = "Nothing was linked. Go back to the game to try again.";
    if (!answer.get("code")) return page(400, "Google Drive wasn't linked", again);
    const granted = await askGoogle(env, "/token", {
      ...googleClient(env), grant_type: "authorization_code", code: answer.get("code"), redirect_uri: callbackAddress(request),
    });
    if (!granted.ok || !granted.refresh_token || !String(granted.scope ?? "").split(" ").includes(DRIVE_SCOPE)) {
      return page(400, "Google Drive wasn't linked", again);
    }
    await env.DB.prepare(
      `INSERT INTO drive_links (account_id, permission, linked_at) VALUES (?, ?, ?)
       ON CONFLICT(account_id) DO UPDATE SET permission = excluded.permission, linked_at = excluded.linked_at`,
    ).bind(asked.account_id, await encryptPermission(env, asked.account_id, granted.refresh_token), now()).run();
    return page(200, "Google Drive is linked", "You can close this page and go back to the game.");
  },

  // A pass for the game to use the drive directly. Google ends it after about an hour.
  async "POST /v1/drive/token"(request, env) {
    const { account } = await requireAccount(request, env);
    if (!driveReady(env)) throw new ApiError(503, "drive_unavailable");
    await limit(env, "drive-token", account.id, 60, 3600);
    const link = await env.DB.prepare("SELECT permission FROM drive_links WHERE account_id = ?").bind(account.id).first();
    if (!link) throw new ApiError(409, "drive_not_linked");
    const pass = await askGoogle(env, "/token", {
      ...googleClient(env), grant_type: "refresh_token", refresh_token: await decryptPermission(env, account.id, link.permission),
    });
    if (pass.error === "invalid_grant") {
      // The player took the permission back at Google. A link made in the meantime stays.
      await env.DB.prepare("DELETE FROM drive_links WHERE account_id = ? AND permission = ?").bind(account.id, link.permission).run();
      throw new ApiError(409, "drive_not_linked");
    }
    if (!pass.ok || !pass.access_token) throw new ApiError(502, "drive_offline");
    return reply(200, { access_token: pass.access_token, expires_in: pass.expires_in });
  },

  async "POST /v1/drive/unlink"(request, env) {
    const { account } = await requireAccount(request, env);
    await unlinkDrive(env, account.id);
    return reply(204);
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
    await unlinkDrive(env, account.id);
    await env.DB.batch(["sessions", "game_saves", "scores", "achievements", "imports"].map((table) => env.DB.prepare(`DELETE FROM ${table} WHERE account_id = ?`).bind(account.id))
      .concat(env.DB.prepare("DELETE FROM accounts WHERE id = ?").bind(account.id)));
    return reply(204);
  },
};

// The browser version asks from a page of its own. Nothing here depends on cookies, so any page may ask.
const FOR_BROWSERS = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, POST, PUT, DELETE",
  "access-control-allow-headers": "authorization, content-type",
  "access-control-max-age": "86400",
};

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: FOR_BROWSERS });
    const response = await answer(request, env);
    for (const [name, value] of Object.entries(FOR_BROWSERS)) response.headers.set(name, value);
    return response;
  },
};

// LevelShareSquare doesn't let other pages read its levels, so the browser version asks here. Only public levels, only
// reading, and nothing is stored. Answers are shared for a short while, because the site counts how often it is asked.
const LEVELS = /^\/v1\/levels\/(filter\/(?:get|featured)|[0-9a-f]{24}(?:\/code)?)$/;

async function passLevels(path, search, env) {
  const response = await fetch(`${env.LEVEL_SITE ?? "https://levelsharesquare.com"}/api/levels/${path}${search}`, {
    headers: { "user-agent": "Definitive-Edition" }, cf: { cacheEverything: true, cacheTtlByStatus: { "200-299": 60, "300-599": 0 } },
  }).catch(() => { throw new ApiError(502, "no_level_site"); });
  return new Response(response.body, { status: response.status, headers: { "content-type": response.headers.get("content-type") ?? "application/json", "cache-control": "max-age=60" } });
}

async function answer(request, env) {
  const { pathname, search } = new URL(request.url);
  const route = `${request.method} ${pathname}`;
  try {
    const [, levels] = (request.method === "GET" && pathname.match(LEVELS)) || [];
    if (levels) return await passLevels(levels, search, env);
    const [, game, thing] = pathname.match(/^\/v1\/games\/([a-z0-9]+)\/([a-z]+)$/) ?? [];
    const gameRoute = `${request.method} ${thing}`;
    if (GAMES.has(game) && Object.hasOwn(gameRoutes, gameRoute)) return await gameRoutes[gameRoute](request, env, game);
    if (!Object.hasOwn(routes, route)) throw new ApiError(404, "not_found");
    return await routes[route](request, env, request.headers.get("cf-connecting-ip") ?? "unknown");
  } catch (error) {
    if (error instanceof ApiError) return reply(error.status, { error: error.code, ...error.extra });
    console.error(JSON.stringify({ message: "request failed", route, error: String(error?.stack ?? error) }));
    return reply(500, { error: "server_error" });
  }
}
