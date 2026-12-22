// Runs the Worker on this computer with Node's built-in SQLite standing in for D1. No downloads needed.
// "node Server/test/local.mjs 8788" starts it for the game; the tests import it.
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { DatabaseSync } from "node:sqlite";
import { createHash } from "node:crypto";
import worker, { Room } from "../src/index.js";

// --- What a room needs from Cloudflare: sockets in pairs, and storage with an alarm ---

class LocalSocket {
  readyState = 1;
  attachment = null;
  onmessage = () => {};
  onclose = () => {};
  serializeAttachment(value) { this.attachment = structuredClone(value); }
  deserializeAttachment() { return structuredClone(this.attachment); }
  send(text) {
    if (this.readyState !== 1) throw new Error("closed");
    queueMicrotask(() => this.other.onmessage(text));
  }
  close(code = 1000, reason = "") {
    if (this.readyState !== 1) return;
    this.readyState = this.other.readyState = 3;
    queueMicrotask(() => this.other.onclose(code, reason));
  }
}

globalThis.WebSocketPair ??= function () {
  const pair = [new LocalSocket(), new LocalSocket()];
  [pair[0].other, pair[1].other] = [pair[1], pair[0]];
  return pair;
};
globalThis.WebSocketRequestResponsePair ??= class { constructor(request, response) { Object.assign(this, { request, response }); } };

const PlainResponse = globalThis.Response;
globalThis.Response = class extends PlainResponse {
  constructor(body, init) {
    super(body, init?.status === 101 ? {} : init);
    if (init?.status === 101) Object.defineProperties(this, { status: { value: 101 }, webSocket: { value: init.webSocket } });
  }
};

export function makeRooms() {
  const rooms = new Map();
  const make = (name) => {
    const stored = new Map(), sockets = new Set();
    let timer, automatic;
    const storage = {
      get: async (key) => stored.get(key),
      put: async (key, value) => void stored.set(key, value),
      deleteAll: async () => { stored.clear(); clearTimeout(timer); rooms.delete(name); },
      setAlarm: async (time) => { clearTimeout(timer); timer = setTimeout(() => room.alarm(), time - Date.now()); timer.unref(); },
    };
    const room = new Room({
      storage,
      setWebSocketAutoResponse: (pair) => { automatic = pair; },
      getWebSocketAutoResponseTimestamp: (socket) => socket.answered ?? null,
      getWebSockets: () => [...sockets],
      acceptWebSocket(socket) {
        sockets.add(socket);
        socket.onmessage = (text) => {
          if (text !== automatic.request) return room.webSocketMessage(socket, text);
          socket.answered = new Date();
          socket.send(automatic.response);
        };
        socket.onclose = (code, reason) => { sockets.delete(socket); room.webSocketClose(socket, code, reason); };
      },
    });
    return room;
  };
  return {
    idFromName: (name) => name,
    get(name) {
      if (!rooms.has(name)) rooms.set(name, make(name));
      return { fetch: (input, init) => rooms.get(name).fetch(new Request(input, init)) };
    },
    raw: rooms,
  };
}

// Just enough of the WebSocket protocol for short text messages.
function carry(wire, socket) {
  const frame = (opcode, data) => {
    const head = data.length < 126 ? [0x80 | opcode, data.length] : [0x80 | opcode, 126, data.length >> 8, data.length & 255];
    if (wire.writable) wire.write(Buffer.concat([Buffer.from(head), data]));
  };
  socket.onmessage = (text) => frame(1, Buffer.from(text));
  socket.onclose = (code, reason) => { frame(8, Buffer.concat([Buffer.from([code >> 8, code & 255]), Buffer.from(reason)])); wire.end(); };
  let waiting = Buffer.alloc(0);
  wire.on("data", (chunk) => {
    waiting = Buffer.concat([waiting, chunk]);
    while (waiting.length >= 6) {
      let length = waiting[1] & 127, start = 2;
      if (length === 126) { length = waiting.readUInt16BE(2); start = 4; }
      if (length === 127) return wire.destroy();
      if (waiting.length < start + 4 + length) return;
      const mask = waiting.subarray(start, start + 4);
      const data = Buffer.from(waiting.subarray(start + 4, start + 4 + length)).map((byte, i) => byte ^ mask[i & 3]);
      const opcode = waiting[0] & 15;
      waiting = waiting.subarray(start + 4 + length);
      if (opcode === 1 && socket.readyState === 1) socket.send(data.toString());
      else if (opcode === 9) frame(10, data);
      else if (opcode === 8) { frame(8, data); socket.close(); wire.end(); }
    }
  });
  wire.on("error", () => {});
  wire.on("close", () => socket.close(1006));
}

export function makeEnv(file = ":memory:") {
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
  return { PEPPER: "local-test-only", ROOMS: makeRooms(), DB: { prepare, batch: async (list) => { for (const s of list) await s.run(); } }, raw: db };
}

export function listen(port, env = makeEnv()) {
  const server = createServer(async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const body = chunks.length ? Buffer.concat(chunks) : undefined;
    const response = await worker.fetch(new Request(`http://localhost${req.url}`, { method: req.method, headers: req.headers, body }), env);
    res.writeHead(response.status, Object.fromEntries(response.headers));
    res.end(Buffer.from(await response.arrayBuffer()));
  });
  server.on("upgrade", async (req, wire) => {
    const response = await worker.fetch(new Request(`http://localhost${req.url}`, { headers: { ...req.headers } }), env);
    if (response.status !== 101) return wire.end(`HTTP/1.1 ${response.status} Refused\r\ncontent-type: application/json\r\nconnection: close\r\n\r\n${await response.text()}`);
    const accept = createHash("sha1").update(req.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
    wire.write(`HTTP/1.1 101 Switching Protocols\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-accept: ${accept}\r\n\r\n`);
    carry(wire, response.webSocket);
  });
  return new Promise((done) => server.listen(port, "127.0.0.1", () => done(server)));
}

if (process.argv[1]?.endsWith("local.mjs")) {
  const port = Number(process.argv[2] ?? 8788);
  await listen(port);
  console.log(`Account server on http://127.0.0.1:${port}`);
}
