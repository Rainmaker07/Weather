// node --test server/
import { test } from "node:test";
import assert from "node:assert/strict";
import worker, { decide, points, signature } from "./worker.js";

const now = Date.parse("2027-01-01T12:00:00Z");
const device = { place: "Hamburg", rain: true, warnings: true, level: 2 };

test("says each thing once", () => {
  const memory = { warned: [] };
  const rain = [{ minutes: 0, rate: 0 }, { minutes: 20, rate: 1 }];
  const storm = { id: "s", title: "Storm", text: "Gusts.", level: 3 };
  const fog = { id: "f", title: "Fog", text: "Thick.", level: 1 };
  assert.deepEqual(decide(memory, rain, [storm, fog], device, now).map((m) => m.title), ["Storm – Hamburg", "Rain soon – Hamburg"]);
  assert.deepEqual(decide(memory, rain, [storm, fog], device, now + 900e3), []);
  decide(memory, [], null, device, now);
  assert.deepEqual(memory.warned, ["s", "f"], "a failed check forgets nothing");
});

test("reads the radar at the place", () => {
  const data = { latlon_position: { x: 1.2, y: 0.8 }, radar: [{ timestamp: "2027-01-01T12:05:00Z", precipitation_5: [[0, 0], [0, 25]] }] };
  assert.deepEqual(points(data, now), [{ minutes: 5, rate: 3 }]);
});

test("registers only with the key", async () => {
  const stored = new Map();
  const env = { APP_KEY: "secret", DEVICES: { get: async (k) => stored.get(k), put: async (k, v) => stored.set(k, v), delete: async (k) => stored.delete(k) } };
  const ask = (path, key, body) => worker.fetch(new Request(`https://x${path}`, { method: "POST", headers: { Authorization: `Bearer ${key}` }, body: JSON.stringify(body) }), env);
  const body = { token: "ab".repeat(32), lat: 53.55, lon: 9.99, place: "Hamburg", rain: true, warnings: true, level: 1 };
  assert.equal((await ask("/register", "wrong", body)).status, 401);
  assert.equal((await ask("/register", "secret", body)).status, 200);
  assert.equal(stored.size, 1);
  const name = `device:${body.token}`;
  stored.set(name, JSON.stringify({ ...JSON.parse(stored.get(name)), memory: { warned: ["s"] } }));
  assert.equal((await ask("/register", "secret", { ...body, lat: 53.56 })).status, 200);
  assert.deepEqual(JSON.parse(stored.get(name)).memory.warned, ["s"], "moving a little repeats nothing");
  assert.equal((await ask("/unregister", "secret", body)).status, 200);
  assert.equal(stored.size, 0);
});

test("signs for Apple", async () => {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const der = Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey)).toString("base64");
  const token = await signature({ APNS_KEY: `-----BEGIN PRIVATE KEY-----\n${der}\n-----END PRIVATE KEY-----`, APNS_KEY_ID: "K", APPLE_TEAM_ID: "T" }, now);
  const [head, claims, signed] = token.split(".");
  assert.ok(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, pair.publicKey, Buffer.from(signed, "base64url"), new TextEncoder().encode(`${head}.${claims}`)));
});
