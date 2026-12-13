// 26.7 test: loads every page of the built site in Chromium and fails if any request leaves the site.
// Usage: node tools/site_net_check.js <site/dist>
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const dist = path.resolve(process.argv[2] || 'site/dist');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png',
  '.webp': 'image/webp', '.avif': 'image/avif', '.woff2': 'font/woff2', '.txt': 'text/plain', '.xml': 'application/xml', '.json': 'application/json' };
const server = http.createServer((q, s) => {
  let p = path.join(dist, decodeURIComponent(q.url.split('?')[0]));
  if (fs.existsSync(p) && fs.statSync(p).isDirectory()) p = path.join(p, 'index.html');
  if (!fs.existsSync(p)) { s.writeHead(404, { 'content-type': 'text/html' }); return s.end(fs.readFileSync(path.join(dist, '404.html'))); }
  s.writeHead(200, { 'content-type': types[path.extname(p)] || 'application/octet-stream' }); s.end(fs.readFileSync(p));
});
const pages = [];
(function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) walk(p); else if (f.endsWith('.html')) pages.push('/' + path.relative(dist, p).replace(/index\.html$/, '')); } })(dist);
server.listen(0, async () => {
  const port = server.address().port;
  const allowed = new Set(['127.0.0.1', 'github.com', 'objects.githubusercontent.com', 'release-assets.githubusercontent.com']);
  const b = await chromium.launch();
  let bad = 0, bytes = {};
  for (const pg of pages) {
    const p = await b.newPage();
    let total = 0;
    p.on('request', r => { const h = new URL(r.url()).hostname; if (!allowed.has(h) && !r.url().startsWith('data:')) { bad++; console.log('EXTERNAL', pg, r.url()); } });
    p.on('response', async r => { try { if (!/\/_astro\/.*\.(avif|webp|png)$/.test(r.url())) { const body = await r.body(); total += /\.(woff2|png|webp|avif)$/.test(r.url()) ? body.length : zlib.gzipSync(body).length; } } catch {} });
    await p.route(/github/, r => r.abort());
    await p.goto(`http://127.0.0.1:${port}${pg}`, { waitUntil: 'networkidle' });
    bytes[pg] = total;
    await p.close();
  }
  await b.close(); server.close();
  for (const [pg, n] of Object.entries(bytes)) console.log(`${pg.padEnd(22)} ${(n / 1024).toFixed(0)} KB over the wire (gzip), before screenshots${n > 300 * 1024 ? '  OVER 300 KB' : ''}`);
  const over = Object.values(bytes).filter(n => n > 300 * 1024).length;
  console.log(`${pages.length} pages, ${bad} external requests, ${over} over budget`);
  process.exit(bad || over ? 1 : 0);
});
