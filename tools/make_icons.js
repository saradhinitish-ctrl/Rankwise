// Renders the app icon (shared/design/icon.svg) to every Mac and Android size, the site's icon and its OG image.
// Usage: node tools/make_icons.js  (needs Playwright's Chromium).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..');
const svg = fs.readFileSync(path.join(root, 'shared/design/icon.svg'), 'utf8');

// The adaptive-icon foreground: the keycap, R, swipe and star, scaled into the 66/108 safe zone, no background.
const fg = svg
  .replace(/<g clip-path="url\(#sq\)">[\s\S]*?<\/g>\s*<rect x="100"[^>]*\/>/, '<path d="M262 742l500-26 9 78-500 26z" fill="#FFB627"/>')
  .replace('viewBox="0 0 1024 1024"', 'viewBox="-160 -160 1344 1344"');

async function render(page, markup, size, out) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<html><body style="margin:0;background:transparent">${markup.replace('<svg ', `<svg width="${size}" height="${size}" `)}</body></html>`);
  fs.mkdirSync(path.dirname(out), { recursive: true });
  await page.screenshot({ path: out, omitBackground: true });
}

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  const mac = path.join(root, 'app/macos/Runner/Assets.xcassets/AppIcon.appiconset');
  for (const s of [16, 32, 64, 128, 256, 512, 1024]) await render(p, svg, s, path.join(mac, `app_icon_${s}.png`));
  const res = path.join(root, 'app/android/app/src/main/res');
  const dens = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };
  for (const [d, k] of Object.entries(dens)) {
    await render(p, svg.replace('viewBox="0 0 1024 1024"', 'viewBox="100 100 824 824"'), Math.round(48 * k), path.join(res, `mipmap-${d}/ic_launcher.png`));
    await render(p, fg, Math.round(108 * k), path.join(res, `mipmap-${d}/ic_launcher_foreground.png`));
  }
  fs.copyFileSync(path.join(root, 'shared/design/icon.svg'), path.join(root, 'site/public/icon.svg'));
  await b.close();
  console.log('icons written');
})();
