import { defineConfig } from 'astro/config';

// Static output only (26.4). The site address comes from release.json once Vercel has given it.
export default defineConfig({
  output: 'static',
  build: { format: 'directory', inlineStylesheets: 'always' },
  compressHTML: true,
  devToolbar: { enabled: false },
  telemetry: false,
});
