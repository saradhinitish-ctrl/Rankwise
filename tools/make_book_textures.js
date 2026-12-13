// Renders the practice-book textures as seamless tiles (feTurbulence stitchTiles), from the same filters as the
// approved Clothbound mockup. Then run: python3 tools/fix_tile_edges.py app/assets/book
const { chromium } = require('playwright');
const tiles = {
  // paper tooth: fine fibre speckle, warm brown alpha, multiplied over the page
  tooth: [256, `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency=".85" numOctaves="4" seed="4" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .32  0 0 0 0 .26  0 0 0 0 .18  0 0 0 -1.4 .95"/></filter>`],
  // mottle: slow cloudy unevenness of uncoated stock
  mottle: [512, `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency=".006" numOctaves="3" seed="2" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .45  0 0 0 0 .35  0 0 0 0 .22  0 0 0 -1.8 .9"/></filter>`],
  // book-cloth weave: warp and weft threads, white alpha, laid over the cloth colour
  weave: [256, `<filter id="f"><feTurbulence type="turbulence" baseFrequency=".9 .02" numOctaves="2" seed="1" stitchTiles="stitch" result="a"/><feTurbulence type="turbulence" baseFrequency=".02 .9" numOctaves="2" seed="7" stitchTiles="stitch" result="b"/><feBlend in="a" in2="b" mode="screen"/><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 .5 -.12"/></filter>`],
  // ink bite: erosion mask for stamped and pressed marks (white = ink stays)
  bite: [256, `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="3" seed="9" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 -2.2 1.95"/></filter>`],
};
(async () => {
  const b = await chromium.launch();
  for (const [n, [s, f]] of Object.entries(tiles)) {
    const p = await b.newPage({ viewport: { width: s, height: s }, deviceScaleFactor: 1 });
    await p.setContent(`<body style="margin:0;background:transparent"><svg width="${s}" height="${s}">${f}<rect width="${s}" height="${s}" filter="url(#f)"/></svg></body>`);
    await p.screenshot({ path: `${process.argv[2] || 'app/assets/book'}/${n}.png`, omitBackground: true });
    await p.close();
  }
  await b.close();
})();
