// Renders the paper textures as seamless tiles (feTurbulence stitchTiles), from the same filters as the approved mockup.
// After rendering, run tools/fix_tile_edges.py to remove the seam row.
const { chromium } = require('playwright');
const tiles = {
  // kraft board fibres + grain, as alpha over transparent (multiplied over the board colour in the app)
  board: `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="3" seed="3" stitchTiles="stitch" result="g"/><feTurbulence type="fractalNoise" baseFrequency=".0117 .6" numOctaves="2" seed="8" stitchTiles="stitch" result="h"/><feBlend in="g" in2="h" mode="multiply"/><feColorMatrix values="0 0 0 0 .35  0 0 0 0 .27  0 0 0 0 .18  -1.1 0 0 0 .95"/></filter>`,
  // fine paper tooth for notes
  tooth: `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" seed="5" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .35  0 0 0 0 .28  0 0 0 0 .2  0 0 0 .32 0"/></filter>`,
  // light flecks in dark card
  flecks: `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency=".75" numOctaves="2" seed="7" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .92  0 0 0 0 .88  0 0 0 0 .8  0 0 0 9 -7.3"/></filter>`,
  // ink erosion mask for stamped times and the rubber stamp (white = ink stays)
  ink: `<filter id="f"><feTurbulence type="fractalNoise" baseFrequency="1.1" numOctaves="2" seed="9" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 -1.6 1.55"/></filter>`,
};
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 256, height: 256 }, deviceScaleFactor: 1 });
  for (const [n, f] of Object.entries(tiles)) {
    await p.setContent(`<body style="margin:0;background:transparent"><svg width="256" height="256">${f}<rect width="256" height="256" filter="url(#f)"/></svg></body>`);
    await p.screenshot({ path: `${process.argv[2] || "app/assets/desk"}/${n}.png`, omitBackground: true });
  }
  await b.close();
})();
