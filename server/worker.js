// Petrichor's push server, a Cloudflare Worker. The app registers each phone; every few minutes the
// server looks at DWD's radar and warnings and sends a notification through Apple when something is new.
// The rules are the same as in App/Model/Alerting.swift.

const TOPIC = "com.rainmaker07.weathervane";

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (request.method !== "POST" || !["/register", "/unregister"].includes(path)) return new Response("Not found", { status: 404 });
    if (!env.APP_KEY || request.headers.get("Authorization") !== `Bearer ${env.APP_KEY}`) return new Response("Wrong key", { status: 401 });
    const body = await request.json().catch(() => null);
    if (!body || !/^[0-9a-f]{40,200}$/.test(body.token ?? "")) return new Response("Bad request", { status: 400 });
    const key = `device:${body.token}`;
    if (path === "/unregister") {
      await env.DEVICES.delete(key);
      return new Response("ok");
    }
    const { lat, lon, place, rain, warnings, level } = body;
    if (!Number.isFinite(lat) || !Number.isFinite(lon)) return new Response("Bad request", { status: 400 });
    const old = JSON.parse((await env.DEVICES.get(key)) ?? "{}");
    const device = {
      token: body.token, lat, lon, place: String(place ?? "").slice(0, 60),
      rain: !!rain, warnings: !!warnings, level: Number(level) || 1,
      // Kept when the place changes: warnings carry their own identity, and a few steps mustn't repeat them.
      memory: old.memory ?? { warned: [] },
    };
    // The free plan counts writes, so an unchanged registration isn't written again.
    if (JSON.stringify(device) !== JSON.stringify(old)) await env.DEVICES.put(key, JSON.stringify(device));
    return new Response("ok");
  },

  async scheduled(_event, env) {
    const { keys } = await env.DEVICES.list({ prefix: "device:" });
    for (const { name } of keys) {
      try {
        await check(name, env);
      } catch (error) {
        console.log(`Check failed: ${error.message}`);
      }
    }
  },
};

async function check(name, env) {
  const device = JSON.parse(await env.DEVICES.get(name));
  const [points, warnings] = await Promise.all([
    device.rain ? radar(device) : [],
    device.warnings ? alerts(device) : null,
  ]);
  const before = JSON.stringify(device.memory);
  const messages = decide(device.memory, points, warnings, device, Date.now());
  for (const message of messages) {
    const status = await send(device.token, message, env);
    // Apple's way of saying the app is gone.
    if (status === 410) return env.DEVICES.delete(name);
    if (status !== 200) console.log(`Apple answered ${status}`);
  }
  if (JSON.stringify(device.memory) !== before) await env.DEVICES.put(name, JSON.stringify(device));
}

/** What to say, given the coming hour's rain and the warnings. `warnings` is null when they couldn't be checked. */
export function decide(memory, points, warnings, device, now) {
  const found = [];
  if (warnings) {
    const active = warnings.filter((w) => !w.expires || Date.parse(w.expires) > now);
    for (const w of active) {
      if ((w.level ?? 1) >= device.level && !memory.warned.includes(w.id)) {
        found.push({ title: `${w.title} – ${device.place}`, body: w.text });
      }
    }
    memory.warned = active.map((w) => w.id);
  }
  const start = points.find((p) => p.rate >= 0.1);
  if (device.rain && points[0]?.rate === 0 && start && start.minutes <= 45 && now - (memory.rainAt ?? 0) > 2 * 3600e3) {
    memory.rainAt = now;
    found.push({ title: `Rain soon – ${device.place}`, body: `Starting in about ${Math.max(Math.round(start.minutes), 5)} minutes.` });
  }
  return found;
}

async function alerts({ lat, lon }) {
  const response = await fetch(`https://api.brightsky.dev/alerts?lat=${lat}&lon=${lon}`);
  if (response.status === 404) return [];
  if (!response.ok) return null;
  const levels = { minor: 1, moderate: 2, severe: 3, extreme: 4 };
  return (await response.json()).alerts
    .filter((a) => a.status === "actual" && a.response_type !== "allclear")
    .map((a) => ({
      id: a.alert_id, title: a.event_en ?? a.headline_en ?? a.event_de ?? "Weather warning",
      text: a.description_en ?? a.description_de ?? "", level: levels[a.severity], expires: a.expires,
    }));
}

async function radar({ lat, lon }) {
  const now = Date.now();
  const query = new URLSearchParams({
    lat, lon, distance: 1000, format: "plain",
    date: new Date(now - 300e3).toISOString(), last_date: new Date(now + 3600e3).toISOString(),
  });
  const response = await fetch(`https://api.brightsky.dev/radar?${query}`);
  if (!response.ok) return [];  // Outside Germany, or the service is down.
  return points(await response.json(), now);
}

/** Millimetres per hour at the place, from five minute amounts in hundredths of a millimetre. */
export function points(data, now) {
  const { x, y } = data.latlon_position;
  return data.radar
    .map((frame) => ({ time: Date.parse(frame.timestamp), grid: frame.precipitation_5 }))
    .filter((f) => f.time > now - 300e3 && f.time <= now + 3600e3)
    .sort((a, b) => a.time - b.time)
    .map((f) => {
      const row = f.grid[Math.min(Math.max(Math.round(y), 0), f.grid.length - 1)];
      return { minutes: Math.max((f.time - now) / 60e3, 0), rate: row[Math.min(Math.max(Math.round(x), 0), row.length - 1)] * 0.12 };
    });
}

const base64url = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const encoded = (value) => base64url(new TextEncoder().encode(JSON.stringify(value)));

let cached;  // Apple refuses a new signature more often than every 20 minutes.

export async function signature(env, now = Date.now()) {
  if (cached && now - cached.at < 40 * 60e3) return cached.token;
  const pem = env.APNS_KEY.replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const body = `${encoded({ alg: "ES256", kid: env.APNS_KEY_ID })}.${encoded({ iss: env.APPLE_TEAM_ID, iat: Math.floor(now / 1000) })}`;
  const signed = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(body));
  cached = { at: now, token: `${body}.${base64url(signed)}` };
  return cached.token;
}

async function send(token, { title, body }, env) {
  const response = await fetch(`https://api.push.apple.com/3/device/${token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${await signature(env)}`,
      "apns-topic": TOPIC, "apns-push-type": "alert", "apns-priority": "10",
    },
    body: JSON.stringify({ aps: { alert: { title, body }, sound: "default" } }),
  });
  return response.status;
}
