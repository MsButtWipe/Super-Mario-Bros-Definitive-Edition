// Pretends to be Google's sign-in and Google Drive, for the tests. Whoever opens the sign-in page agrees at once.
import { createServer } from "node:http";
import { randomUUID } from "node:crypto";

const SCOPE = "https://www.googleapis.com/auth/drive.file";

export function makeGoogle() {
  const google = { codes: new Map(), permissions: new Set(), passes: new Set(), files: new Map(), scope: SCOPE };
  google.answer = async (request) => {
    const url = new URL(request.url);
    const json = (status, body) => Response.json(body, { status });
    if (url.pathname === "/sign-in") {
      const asked = url.searchParams;
      if (asked.get("scope") !== SCOPE || asked.get("access_type") !== "offline" || asked.get("client_id") !== "test-client") return json(400, { error: "bad_sign_in" });
      const code = randomUUID();
      google.codes.set(code, asked.get("redirect_uri"));
      return new Response(null, { status: 302, headers: { location: `${asked.get("redirect_uri")}?${new URLSearchParams({ code, state: asked.get("state") })}` } });
    }
    if (url.pathname === "/token") {
      const form = new URLSearchParams(await request.text());
      if (form.get("client_secret") !== "test-secret") return json(401, { error: "invalid_client" });
      const answer = {};
      if (form.get("grant_type") === "authorization_code") {
        if (google.codes.get(form.get("code")) !== form.get("redirect_uri")) return json(400, { error: "invalid_grant" });
        google.codes.delete(form.get("code"));
        answer.refresh_token = `permission-${randomUUID()}`;
        google.permissions.add(answer.refresh_token);
      } else if (!google.permissions.has(form.get("refresh_token"))) return json(400, { error: "invalid_grant" });
      answer.access_token = `pass-${randomUUID()}`;
      google.passes.add(answer.access_token);
      return json(200, { ...answer, expires_in: 3599, scope: google.scope });
    }
    if (url.pathname === "/revoke") {
      google.permissions.delete(new URLSearchParams(await request.text()).get("token"));
      return json(200, {});
    }
    if (!google.passes.has((request.headers.get("authorization") ?? "").replace("Bearer ", ""))) return json(401, { error: { code: 401 } });
    if (url.pathname === "/drive/v3/files" && request.method === "GET") {
      const [, key, value] = url.searchParams.get("q").match(/key='(\w+)' and value='(\w+)'/);
      return json(200, { files: [...google.files].filter(([, file]) => file.about.appProperties?.[key] === value).map(([id]) => ({ id })) });
    }
    if (url.pathname === "/upload/drive/v3/files" && request.method === "POST") {
      const boundary = request.headers.get("content-type").match(/boundary=(\S+)/)[1];
      const parts = Buffer.from(await request.arrayBuffer()).toString("latin1").split(`--${boundary}`).slice(1, -1)
        .map((part) => part.slice(part.indexOf("\r\n\r\n") + 4, -2));
      const id = randomUUID();
      google.files.set(id, { about: JSON.parse(parts[0]), bytes: Buffer.from(parts[1], "latin1") });
      return json(200, { id });
    }
    const updated = google.files.get(url.pathname.match(/^\/upload\/drive\/v3\/files\/(.+)$/)?.[1]);
    if (updated && request.method === "PATCH") {
      updated.bytes = Buffer.from(await request.arrayBuffer());
      return json(200, {});
    }
    const file = google.files.get(url.pathname.match(/^\/drive\/v3\/files\/(.+)$/)?.[1]);
    return file && url.searchParams.get("alt") === "media" ? new Response(file.bytes) : json(404, { error: { code: 404 } });
  };
  return google;
}

export function listen(port, google = makeGoogle()) {
  const server = createServer(async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const response = await google.answer(new Request(`http://${req.headers.host}${req.url}`, {
      method: req.method, headers: req.headers, body: chunks.length ? Buffer.concat(chunks) : undefined,
    }));
    res.writeHead(response.status, Object.fromEntries(response.headers));
    res.end(Buffer.from(await response.arrayBuffer()));
  });
  return new Promise((done) => server.listen(port, "127.0.0.1", () => done(server)));
}
