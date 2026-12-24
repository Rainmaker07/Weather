// Writes the background pictures into the asset catalogue. Usage: node scripts/backgrounds/render.js [part of a picture's name]
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const out = path.join(__dirname, '../../App/Assets.xcassets/Backgrounds');
const wanted = name => name.includes(process.argv[2] ?? '');
const scenes = ['clear', 'partly', 'overcast', 'fog', 'rain', 'storm', 'snow', 'clear-night', 'partly-night'];
function save(name, file, url, scale) {
  const dir = path.join(out, name + '.imageset'); fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, file), Buffer.from(url.split(',')[1], 'base64'));
  const image = { filename: file, idiom: 'universal' }; if (scale) image.scale = scale;
  fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [image], info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
}
(async () => {
  const browser = await chromium.launch();
  fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
  await Promise.all(['sky', 'hills', 'window', 'lines'].map(async style => {
    const page = await browser.newPage(); page.on('pageerror', e => { console.error(style, e.message); process.exitCode = 1 });
    await page.addScriptTag({ path: path.join(__dirname, 'draw.js') });
    for (const k of scenes) if (wanted(`${style}-${k}`)) save(`${style}-${k}`, 'picture.jpg', await page.evaluate(a => picture(...a), [style, k]));
    if (style == 'window' && wanted('window-drop')) save('window-drop', 'drop.png', await page.evaluate(() => runner()), '3x');
  }));
  await browser.close();
})();
