// Draws the still pictures behind the Today screen. Anything that moves (rain, snow, lightning in
// the sky, running drops, ripples) is added by App/Views/Backdrop.swift.
let W = 440, H = 956;
function rng(s) { return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296 } }
const P = (() => { const r = rng(7), a = [...Array(256).keys()]; for (let i = 255; i; i--) { const j = r() * (i + 1) | 0; [a[i], a[j]] = [a[j], a[i]] } return a.concat(a) })();
const L = (a, b, t) => a + (b - a) * t, S = t => t * t * (3 - 2 * t), cl = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), ss = (a, b, x) => S(cl((x - a) / (b - a)));
/// Smooth noise; `p` makes it repeat every p units across.
function n2(x, y, p = 256) {
  const i = Math.floor(x), j = Math.floor(y), u = S(x - i), v = S(y - j), m = a => ((a % p) + p) % p;
  const h = (a, b) => P[P[m(a) & 255] + (b & 255)] / 255;
  return L(L(h(i, j), h(i + 1, j), u), L(h(i, j + 1), h(i + 1, j + 1), u), v);
}
function fbm(x, y, o = 5) { let s = 0, a = .5; for (; o--;) { s += a * n2(x, y); x = x * 2.03 + 17; y = y * 2.03 + 9; a *= .5 } return s }
function wrapped(x, y, p, o) { let s = 0, a = .5; for (; o--;) { s += a * n2(x, y, p); x *= 2; y = y * 2 + 9.3; p *= 2; a *= .5 } return s }
const rgb = h => [1, 3, 5].map(i => parseInt(h.substr(i, 2), 16)), mix = (a, b, t) => a.map((v, i) => L(v, b[i], t)), css = (c, a = 1) => `rgba(${c.map(Math.round)},${a})`;
function grad(g, cs) { const l = g.createLinearGradient(0, 0, 0, H); cs.forEach((c, i) => l.addColorStop(i / (cs.length - 1), c)); g.fillStyle = l; g.fillRect(0, 0, W, H) }
function px(g, s, f) {
  const c = document.createElement('canvas'), w = c.width = Math.round(W * s), h = c.height = Math.round(H * s), q = c.getContext('2d'), d = q.createImageData(w, h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const v = f(x / s, y / s), k = (y * w + x) * 4; d.data[k] = v[0]; d.data[k + 1] = v[1]; d.data[k + 2] = v[2]; d.data[k + 3] = v[3] * 255 }
  q.putImageData(d, 0, 0); g.imageSmoothingQuality = 'high'; g.drawImage(c, 0, 0, W, H);
}
function glow(g, x, y, r, c, a) { const l = g.createRadialGradient(x, y, 0, x, y, r); l.addColorStop(0, css(c, a)); l.addColorStop(.35, css(c, a * .35)); l.addColorStop(1, css(c, 0)); g.fillStyle = l; g.fillRect(0, 0, W, H) }
function stars(g, n, maxY = H) { const r = rng(21); for (let i = 0; i < n; i++) { g.fillStyle = `rgba(255,255,255,${.25 + r() * .7})`; g.beginPath(); g.arc(3 + r() * (W - 6), r() * maxY, .4 + r() ** 4 * 1.6, 0, 7); g.fill() } }
function bolt(g, x, y, len, seed) {
  const r = rng(seed);
  const go = (x, y, len, w) => {
    const pts = [[x, y]]; let d = 0;
    while (d < len) { const s = 9 + r() * 16; d += s; x += (r() - .52) * 24; y += s; pts.push([x, y]); if (w > 1.6 && r() < .22) go(x, y, len * .3, w * .45) }
    for (const [lw, c] of [[w * 7, 'rgba(170,170,255,.10)'], [w * 3, 'rgba(200,200,255,.25)'], [w, 'rgba(255,255,255,.95)']]) { g.strokeStyle = c; g.lineWidth = lw; g.lineJoin = 'round'; g.beginPath(); pts.forEach((p, i) => i ? g.lineTo(...p) : g.moveTo(...p)); g.stroke() }
  };
  go(x, y, len, 2.4);
}
const night = k => k.endsWith('-night');

const styles = {
  // Wide, and the left and right edges meet, so that the clouds can drift past.
  sky(g, k) {
    grad(g, { clear: ['#1b6fb8', '#4f9fd8', '#a9d3ea'], partly: ['#2a74b4', '#5e9fcd', '#a9cbdd'], overcast: ['#5b7083', '#7c909f', '#9dacb5'], fog: ['#8b989e', '#a3adb0', '#b4bcbc'], rain: ['#2c3a49', '#435465', '#5d6f7e'], storm: ['#17182b', '#2c2c47', '#4a4763'], snow: ['#7f93a8', '#a3b4c4', '#c9d4dd'], 'clear-night': ['#0c1430', '#18204a', '#2c2f5e'], 'partly-night': ['#0e1631', '#1b2249', '#2f3259'] }[k]);
    if (night(k)) stars(g, 420);
    const lo = { clear: [176, 205, 226], partly: [150, 180, 205], overcast: [80, 98, 115], fog: [140, 151, 156], rain: [39, 51, 64], storm: [20, 21, 38], snow: [112, 129, 148], 'clear-night': [11, 18, 42], 'partly-night': [22, 26, 54] }[k];
    const hi = { clear: [255, 255, 255], partly: [255, 255, 255], overcast: [214, 222, 228], fog: [206, 212, 212], rain: [128, 144, 158], storm: [112, 108, 142], snow: [238, 243, 247], 'clear-night': [116, 112, 160], 'partly-night': [128, 126, 170] }[k];
    const cover = { clear: .585, partly: .47, overcast: .36, fog: .3, rain: .34, storm: .34, snow: .38, 'clear-night': .56, 'partly-night': .46 }[k];
    const most = k == 'fog' ? .6 : night(k) ? .88 : .95, bump = k == 'fog' ? 1.2 : 3.6;
    px(g, 1.5, (x, y) => {
      const u = x / W * 5, v = y / 100, w = wrapped(u + 1, v + 2, 5, 4) * 1.3;
      const d = wrapped(u + w, v + w * .6 + 3, 5, 6), e = wrapped(u + w - .1, v + w * .6 + 2.86, 5, 6);
      return [...mix(lo, hi, cl(.52 + (d - e) * bump + (d - .5) * .8)), ss(cover, cover + .24, d) * most];
    });
  },

  hills(g, k) {
    const c = { clear: ['#3d95c9', '#8cc6dc', '#f6dfb4'], partly: ['#4d93bd', '#98c0d0', '#e9dcc0'], overcast: ['#6d8290', '#93a5ad', '#c2ccca'], fog: ['#93a1a5', '#b3bdbe', '#cfd5d3'], rain: ['#33454f', '#54686f', '#83959a'], storm: ['#1c1b30', '#3a3552', '#76607a'], snow: ['#8fa3b5', '#b7c5d1', '#e2e8ec'], 'clear-night': ['#0a1230', '#1b2653', '#46487c'], 'partly-night': ['#0d1531', '#1f294f', '#474a75'] }[k];
    grad(g, c);
    if (night(k)) { stars(g, 170, 560); glow(g, 72, 205, 160, [230, 232, 255], .55); g.fillStyle = '#f1f0e4'; g.beginPath(); g.arc(72, 205, 20, 0, 7); g.fill() }
    if (k == 'clear' || k == 'partly') { glow(g, 335, 385, 360, [255, 240, 190], k == 'clear' ? .95 : .7); g.fillStyle = '#fff8e0'; g.beginPath(); g.arc(335, 385, 29, 0, 7); g.fill() }
    if (k.startsWith('partly')) px(g, 1.5, (x, y) => { const w = fbm(x / 150, y / 70, 4), d = fbm(x / 170 + w + 5, y / 75 + w * .5 + 1, 6), e = fbm(x / 170 + w + 4.9, y / 75 + w * .5 + .87, 6); return [...mix(night(k) ? [36, 42, 78] : [165, 190, 205], night(k) ? [120, 122, 165] : [255, 255, 255], cl(.55 + (d - e) * 3.4)), ss(.47, .68, d) * .9 * ss(470, 330, y)] });
    else if (!k.startsWith('clear')) px(g, 1, (x, y) => { const d = fbm(x / 190 + 2, y / 60, 5); return [...mix(rgb(c[0]), rgb(c[2]), d * 1.1), ss(.35, .65, d) * .6 * ss(560, 230, y)] });
    if (k == 'storm') { glow(g, 62, 330, 250, [200, 180, 255], .5); bolt(g, 58, 180, 260, 12) }
    const far = rgb({ clear: '#a9cfc6', partly: '#a3c5c0', overcast: '#a0b0b2', fog: '#b4bfc0', rain: '#71858b', storm: '#5b4f6b', snow: '#cfd9e1', 'clear-night': '#3a3f70', 'partly-night': '#3a406a' }[k]);
    const near = rgb({ clear: '#17493f', partly: '#1b473f', overcast: '#24423f', fog: '#4a6265', rain: '#142c31', storm: '#100f1f', snow: '#5d7488', 'clear-night': '#070c20', 'partly-night': '#080d20' }[k]), mist = rgb(c[2]);
    const haze = { clear: .22, partly: .25, overcast: .42, fog: .85, rain: .36, storm: .16, snow: .5 }[k] ?? .13;
    for (let i = 0; i < 7; i++) {
      const t = i / 6, b = 440 + i * 66, am = 105 - i * 9, f = 105 + i * 19, yy = x => b - am * (fbm(x / f + i * 11.3, i * 3.7, i < 2 ? 6 : 3) - .35) * 1.5, c = mix(far, near, t ** .85);
      g.beginPath(); g.moveTo(0, H); for (let x = 0; x <= W; x++) g.lineTo(x, yy(x)); g.lineTo(W, H); g.fillStyle = css(c); g.fill();
      if (i >= 2) {
        const r = rng(40 + i), sz = 8 + i * 4;
        for (let x = -5; x < W + 5; x += sz * (.32 + r() * .5)) {
          if (fbm(x / 60 + i * 5, 8, 3) < .42) continue;
          const h = sz * (1 + r() * 1.1), y = yy(x) + 3; g.fillStyle = css(k == 'snow' ? mix(c, [40, 62, 82], .45) : mix(c, [0, 0, 0], .16)); g.beginPath();
          for (let q = 0; q < 3; q++) { const ty = y - h + q * h * .24, bw = h * (.13 + q * .075); g.moveTo(x, ty); g.lineTo(x + bw, ty + h * .46); g.lineTo(x - bw, ty + h * .46) } g.fill();
          if (k == 'snow') { g.fillStyle = 'rgba(255,255,255,.75)'; g.beginPath(); g.moveTo(x, y - h); g.lineTo(x + h * .09, y - h * .66); g.lineTo(x - h * .09, y - h * .66); g.fill() }
        }
      }
      const l = g.createLinearGradient(0, b - 25, 0, b + 95); l.addColorStop(0, css(mist, 0)); l.addColorStop(1, css(mist, haze * (1 - t * .7))); g.fillStyle = l; g.fillRect(0, b - 25, W, H);
    }
  },

  window(g, k) {
    grad(g, { clear: ['#79b9cf', '#a9cf9a', '#4c7f4d'], partly: ['#82b0c6', '#a3c3a0', '#527a58'], overcast: ['#8c9ea6', '#7f948c', '#4c6259'], fog: ['#a3aeb0', '#a3afab', '#84938e'], rain: ['#465b66', '#3c544f', '#1e312e'], storm: ['#27263c', '#2d2e42', '#12141f'], snow: ['#b9c8d4', '#a5b6c2', '#73899a'], 'clear-night': ['#0b1430', '#141a38', '#0a0d1c'], 'partly-night': ['#141c36', '#1b213c', '#0e1120'] }[k]);
    const r = rng(68), pal = { clear: ['#fff3b8', '#d7f0a4', '#ffe08a', '#8fc77e'], partly: ['#f5efc8', '#cfe3b0', '#f3dda0', '#94bf90'], overcast: ['#c3cfcb', '#a3b7a9', '#dfe4df'], fog: ['#dfe4e2', '#c9d2ce'], rain: ['#ffc779', '#8fb3a8', '#e98a5c', '#a6c4cf'], storm: ['#ffb867', '#8f86c9', '#5d6aa8'], snow: ['#ffe3b0', '#ffffff', '#d3e1ec'] }[k] ?? ['#ffc266', '#ff8f5c', '#7ea2ff', '#ffe2a6', '#6fd0c0'];
    g.save(); g.filter = 'blur(6px)';
    for (let i = 0; i < 105; i++) { const y = 200 + r() ** .7 * H * .8, R = 10 + r() * 28, c = rgb(pal[r() * pal.length | 0]), x = r() * W, a = ({ overcast: .13, fog: .09, snow: .2, 'partly-night': .19 }[k] ?? .24) * (.5 + r()); g.fillStyle = css(c, a); g.beginPath(); g.arc(x, y, R, 0, 7); g.fill(); g.strokeStyle = css(c, a * .8); g.lineWidth = 1.2; g.stroke() }
    g.restore();
    if (k == 'clear' || k == 'partly') {
      const a = k == 'clear' ? 1 : .5; glow(g, 372, 30, 480, [255, 244, 200], .9 * a); g.save(); g.globalCompositeOperation = 'screen'; g.filter = 'blur(24px)';
      for (let i = 0; i < 5; i++) { g.fillStyle = `rgba(255,240,190,${(.10 + .03 * i) * a})`; g.beginPath(); g.moveTo(390, -20); g.lineTo(-150 + i * 125, H); g.lineTo(-85 + i * 125, H); g.fill() } g.restore();
    }
    if (k == 'overcast' || k == 'fog') px(g, .5, (x, y) => [222, 230, 232, (k == 'fog' ? .35 : .22) + .32 * fbm(x / 130, y / 130, 4)]);
    if (k == 'storm') { glow(g, 335, 400, 320, [200, 190, 255], .6); g.save(); g.filter = 'blur(5px)'; bolt(g, 340, 350, 270, 77); g.restore() }
    if (k == 'rain' || k == 'storm') {
      px(g, .5, () => [200, 215, 220, .10]);
      const q = rng(77), bg = document.createElement('canvas'); bg.width = W; bg.height = H; bg.getContext('2d').drawImage(g.canvas, 0, 0, W, H);
      for (let i = 0; i < 850; i++) drop(g, bg, q() * W, q() * H, .5 + q() * 1.6);
      for (let i = 0; i < 9; i++) { const x = q() * W, y = 120 + q() * H * .85, l = 80 + q() * 200, R = 4.5 + q() * 3; const a = g.createLinearGradient(0, y - l, 0, y); a.addColorStop(0, 'rgba(20,34,40,0)'); a.addColorStop(1, 'rgba(20,34,40,.38)'); g.strokeStyle = a; g.lineWidth = R * 1.5; g.lineCap = 'round'; g.beginPath(); g.moveTo(x + Math.sin(i) * 5, y - l); g.bezierCurveTo(x - 6, y - l * .6, x + 6, y - l * .3, x, y); g.stroke(); for (let j = 0; j < 6; j++) drop(g, bg, x + (q() - .5) * 5, y - l * q(), 1 + q() * 1.6); drop(g, bg, x, y, R, 1.3) }
      for (let i = 0; i < 125; i++) drop(g, bg, q() * W, q() * H, 2 + q() ** 2.5 * 7, 1 + q() * .2);
    }
    if (k == 'snow') px(g, 2, (x, y) => { const e = Math.min(x, W - x, y * 1.1 + 40, (H - y) * .8), rg = 1 - Math.abs(fbm(x / 26, y / 26, 5) * 2 - 1), cr = 1 - Math.abs(n2(x / 7 + y / 11, y / 7 - x / 11) * 2 - 1); return [244, 250, 255, cl(ss(95, -10, e + rg * 55 - 20) * (.45 + .55 * cr ** 2) + .05)] });
  },

  lines(g, k) {
    grad(g, { clear: ['#d9824a', '#c65f52', '#7a3b57'], partly: ['#b98159', '#9a6a66', '#5c4560'], overcast: ['#51686f', '#3f565f', '#2b3f49'], fog: ['#7d8a8c', '#6d7b7e', '#55646a'], rain: ['#1c5566', '#16414f', '#0d2b38'], storm: ['#3a2757', '#2a1d45', '#150f28'], snow: ['#7c9cb8', '#6484a3', '#456482'], 'clear-night': ['#141b45', '#101538', '#090c22'], 'partly-night': ['#1c2446', '#171d3b', '#0e1228'] }[k]);
    const lc = { clear: [255, 225, 170], partly: [250, 222, 190], overcast: [205, 220, 222], fog: [228, 234, 232], rain: [130, 220, 225], storm: [200, 160, 255], snow: [240, 248, 255], 'clear-night': [140, 155, 255], 'partly-night': [160, 172, 235] }[k];
    const N = { clear: 11, partly: 13, overcast: 15, fog: 8, rain: 17, storm: 30, snow: 13, 'clear-night': 9, 'partly-night': 12 }[k], o = { clear: 5.1, partly: 9.4, overcast: 8.5, fog: 12.2, rain: 6.8, storm: 8.5, snow: 6.8, 'clear-night': 8.5, 'partly-night': 14.3 }[k];
    const f = (x, y) => { let v = fbm(x / 350 + 3.1, y / 350 + o, 3); if (k == 'clear') v += .55 * Math.exp(-((x - 340) ** 2 + (y - 170) ** 2) / 30000); if (k == 'storm') v -= .6 * Math.exp(-((x - 305) ** 2 + (y - 440) ** 2) / 24000); return v * N };
    px(g, SCALE, (x, y) => { const v = f(x, y), gx = f(x + .5, y) - v, gy = f(x, y + .5) - v, s = Math.hypot(gx, gy) * 2 + 1e-5, d = Math.abs(v - Math.round(v)) / s, maj = ((Math.round(v) % 4) + 4) % 4 == 0, b = ((Math.floor(v) % N) + N) % N / N; return [...lc, Math.max(cl((maj ? 1.3 : .8) - d + .3) * (maj ? .75 : .38), b * .13)] });
    if (night(k)) stars(g, 140); if (k == 'storm') bolt(g, 325, 390, 245, 31);
  },
};

/// A drop of water on glass. It shows `bg` upside down.
function drop(g, bg, x, y, R, e = 1, colour = '#345') {
  g.save(); g.shadowColor = 'rgba(0,0,0,.35)'; g.shadowBlur = R * .7 * SCALE; g.shadowOffsetY = R * .25 * SCALE; g.beginPath(); g.ellipse(x, y, R, R * e, 0, 0, 7); g.fillStyle = colour; g.fill(); g.restore();
  g.save(); g.beginPath(); g.ellipse(x, y, R, R * e, 0, 0, 7); g.clip(); g.translate(x, y); g.scale(1, -1); const s = Math.min(R * 7, 90);
  if (bg) g.drawImage(bg, cl(x - s, 0, W - 2 * s), cl(y - s, 0, H - 2 * s), 2 * s, 2 * s, -R * 1.2, -R * e * 1.2, 2.4 * R, 2.4 * R * e);
  g.scale(1, -1); const l = g.createLinearGradient(0, -R * e, 0, R * e); l.addColorStop(0, 'rgba(0,10,20,.5)'); l.addColorStop(.55, 'rgba(0,0,0,0)'); l.addColorStop(1, 'rgba(255,255,255,.45)'); g.fillStyle = l; g.fillRect(-R * 2, -R * 2, R * 4, R * 4); g.restore();
  if (R > 2) { g.fillStyle = 'rgba(255,255,255,.85)'; g.beginPath(); g.ellipse(x - R * .35, y - R * e * .42, R * .17, R * .12, -.5, 0, 7); g.fill() }
}

let SCALE = 1;
function picture(style, k) {
  W = style == 'sky' ? 780 : 440; SCALE = style == 'sky' ? 1.5 : 2.7;
  const c = document.createElement('canvas'); c.width = Math.round(W * SCALE); c.height = Math.round(H * SCALE);
  const g = c.getContext('2d'); g.scale(SCALE, SCALE); styles[style](g, k);
  return c.toDataURL('image/jpeg', style == 'sky' ? .9 : .82);
}
/// A drop with the wet trail it leaves, 16 by 150 points at 3x.
function runner() {
  SCALE = 3; const c = document.createElement('canvas'); c.width = 48; c.height = 450; const g = c.getContext('2d'); g.scale(3, 3);
  const a = g.createLinearGradient(0, 0, 0, 140); a.addColorStop(0, 'rgba(20,34,40,0)'); a.addColorStop(1, 'rgba(20,34,40,.38)'); g.strokeStyle = a; g.lineWidth = 7; g.lineCap = 'round'; g.beginPath(); g.moveTo(8, 4); g.lineTo(8, 138); g.stroke();
  drop(g, null, 8, 138, 5, 1.3, '#6d827d'); return c.toDataURL('image/png');
}
