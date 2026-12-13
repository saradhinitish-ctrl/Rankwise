// The Open Graph image (26.7): the hero's sticker composition, 1200x630, from the built site.
// Usage: node tools/make_og.js  (after the site is built)
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const dist = path.resolve(__dirname, '../site/dist');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.webp': 'image/webp', '.avif': 'image/avif', '.woff2': 'font/woff2' };
const server = http.createServer((q, s) => {
  let p = path.join(dist, decodeURIComponent(q.url.split('?')[0]));
  if (fs.existsSync(p) && fs.statSync(p).isDirectory()) p = path.join(p, 'index.html');
  if (!fs.existsSync(p)) { s.writeHead(404); return s.end(); }
  s.writeHead(200, { 'content-type': types[path.extname(p)] || 'application/octet-stream' }); s.end(fs.readFileSync(p));
});
server.listen(0, async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1200, height: 630 }, reducedMotion: 'reduce', colorScheme: 'light' });
  await p.goto(`http://127.0.0.1:${server.address().port}/`, { waitUntil: 'networkidle' });
  await p.addStyleTag({ content: '.nav{display:none} .hero{padding:58px 0 0} .hero .caption,.hero .keys{display:none} .wrap{width:1080px}' });
  await p.waitForTimeout(400);
  await p.screenshot({ path: path.resolve(__dirname, '../site/public/og.png') });
  await b.close(); server.close();
  console.log('wrote site/public/og.png');
});
