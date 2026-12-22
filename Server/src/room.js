// One online room: a Durable Object that passes messages between the players in it. Nothing about a player is stored;
// the room only remembers that it exists, and forgets itself once everyone has been gone for a while.
// Messages are JSON texts whose "t" says what they are. From a player: hello {name}, p {d}, say {text}, and a bare "ping".
// To a player: welcome {id, players}, join {id, name}, leave {id}, p {id, d}, say {id, text}, and a bare "pong".

export const MAX_PLAYERS = 8;
const EMPTY_FOR = 120_000;
const SWEEP_EVERY = 30_000;
const SILENT_FOR = 40_000;
const HELLO_WITHIN = 15_000;
const MAX_MESSAGE = 1_000;
const MAX_TEXT = 100;
const MAX_PER_SECOND = 40;

// Printable ASCII, the only characters the games can show.
const clean = (text, length) => String(text ?? "").replace(/[^ -~]/g, "").trim().slice(0, length);

export class Room {
  constructor(ctx) {
    this.ctx = ctx;
    this.rates = new WeakMap();
    // Answered without waking the room, and noted with a time, which tells whether a player is still there.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(request) {
    const { pathname } = new URL(request.url);
    const { storage } = this.ctx;
    if (pathname === "/create") {
      if (await storage.get("open")) return new Response(null, { status: 409 });
      await storage.put("open", true);
      await storage.setAlarm(Date.now() + EMPTY_FOR);
      return new Response(null, { status: 201 });
    }
    if (!(await storage.get("open"))) return new Response(null, { status: 404 });
    if (this.sockets().length >= MAX_PLAYERS) return new Response(null, { status: 409 });
    if (pathname === "/check") return new Response(null, { status: 204 });
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ since: Date.now() });
    await storage.setAlarm(Date.now() + SWEEP_EVERY);
    return new Response(null, { status: 101, webSocket: client });
  }

  sockets() {
    return this.ctx.getWebSockets().filter((socket) => socket.readyState === 1);
  }

  players() {
    return this.sockets().map((socket) => ({ socket, ...socket.deserializeAttachment() })).filter((player) => player.id);
  }

  send(message, except) {
    const text = JSON.stringify(message);
    for (const { socket } of this.players()) {
      if (socket !== except) try { socket.send(text); } catch {}
    }
  }

  tooFast(socket) {
    const second = Math.floor(Date.now() / 1000);
    const rate = this.rates.get(socket);
    if (rate?.second !== second) this.rates.set(socket, { second, count: 1 });
    else if (++rate.count > MAX_PER_SECOND) return true;
    return false;
  }

  webSocketMessage(socket, text) {
    if (typeof text !== "string" || text.length > MAX_MESSAGE || this.tooFast(socket)) return this.drop(socket, 1008, "refused");
    let message;
    try { message = JSON.parse(text); } catch {}
    if (!message || typeof message !== "object") return this.drop(socket, 1008, "refused");
    const { id, since } = socket.deserializeAttachment();
    if (message.t === "hello" && !id) {
      const players = this.players();
      const name = clean(message.name, 16) || "Player";
      // The lowest free number, so everyone sees the same colours.
      let mine = 1;
      while (players.some((player) => player.id === mine)) mine++;
      socket.serializeAttachment({ id: mine, name, since });
      socket.send(JSON.stringify({ t: "welcome", id: mine, players: players.map(({ id, name }) => ({ id, name })) }));
      this.send({ t: "join", id: mine, name }, socket);
    } else if (message.t === "p" && id && message.d && typeof message.d === "object") {
      this.send({ t: "p", id, d: message.d }, socket);
    } else if (message.t === "say" && id) {
      const said = clean(message.text, MAX_TEXT);
      if (said) this.send({ t: "say", id, text: said });
    }
  }

  async webSocketClose(socket) {
    this.left(socket);
    // The other side only counts as closed once it gets an answer.
    try { socket.close(); } catch {}
    if (!this.sockets().some((other) => other !== socket)) await this.ctx.storage.setAlarm(Date.now() + EMPTY_FOR);
  }

  webSocketError(socket) {
    return this.webSocketClose(socket);
  }

  left(socket) {
    const { id, since } = socket.deserializeAttachment() ?? {};
    if (!id) return;
    // Forgetting the number first means nobody is told twice.
    socket.serializeAttachment({ since });
    this.send({ t: "leave", id }, socket);
  }

  drop(socket, code, reason) {
    this.left(socket);
    try { socket.close(code, reason); } catch {}
  }

  async alarm() {
    const time = Date.now();
    const wasEmpty = this.sockets().length === 0;
    for (const socket of this.sockets()) {
      const { id, since } = socket.deserializeAttachment();
      const heard = this.ctx.getWebSocketAutoResponseTimestamp(socket)?.getTime() ?? since;
      if (time - heard > SILENT_FOR || (!id && time - since > HELLO_WITHIN)) this.drop(socket, 1001, "silent");
    }
    if (this.sockets().length > 0) return this.ctx.storage.setAlarm(time + SWEEP_EVERY);
    if (wasEmpty) return this.ctx.storage.deleteAll();
    return this.ctx.storage.setAlarm(time + EMPTY_FOR);
  }
}
