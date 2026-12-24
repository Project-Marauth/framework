// Renders the interface glyph set: every SVG in lucide/ (Lucide, ISC licence) and custom/ (framework-drawn marks on the same 24 unit grid)
// becomes a white-on-transparent PNG mask under content/materials/marauth/glyphs/, stroked at one shared weight so the family reads as one.
// Usage: node build.js [--sheet], then python bleed.py ../../content/materials/marauth/glyphs to force every mask white.
// PLAYWRIGHT_CORE points at playwright-core; --sheet also writes a review sheet of every glyph at 48/32/24/16 px to the temp folder.
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { chromium } = require(process.env.PLAYWRIGHT_CORE || 'playwright-core');

const HERE = __dirname;
const SIZE = 256;
const STROKE = 1.5;
const OUTPUT = path.resolve(HERE, '..', '..', 'content', 'materials', 'marauth', 'glyphs');
const SHEET = path.join(os.tmpdir(), 'marauth-glyph-sheet.png');
const CHROME = path.join(process.env.LOCALAPPDATA, 'ms-playwright', 'chromium_headless_shell-1243', 'chrome-headless-shell-win64', 'chrome-headless-shell.exe');

function collect() {
    const glyphs = [];
    for (const folder of ['lucide', 'custom']) {
        const dir = path.join(HERE, folder);
        for (const file of fs.readdirSync(dir).sort()) {
            if (!file.endsWith('.svg')) continue;
            glyphs.push({ name: file.replace(/\.svg$/, ''), folder, source: fs.readFileSync(path.join(dir, file), 'utf8') });
        }
    }
    return glyphs;
}

function normalise(svg, size) {
    return svg
        .replace(/<!--[\s\S]*?-->/g, '')
        .replace(/class="[^"]*"/, '')
        .replace(/width="24"/, `width="${size}"`)
        .replace(/height="24"/, `height="${size}"`)
        .replace(/stroke-width="2"/, `stroke-width="${STROKE}"`)
        .replace(/stroke="currentColor"/, 'stroke="#ffffff"');
}

async function run() {
    const bSheet = process.argv.includes('--sheet');
    const glyphs = collect();
    fs.mkdirSync(OUTPUT, { recursive: true });

    const browser = await chromium.launch({ executablePath: CHROME });
    const page = await browser.newPage({ viewport: { width: SIZE, height: SIZE }, deviceScaleFactor: 1 });

    for (const glyph of glyphs) {
        await page.setContent(`<html><body style="margin:0;background:transparent">${normalise(glyph.source, SIZE)}</body></html>`);
        const svg = await page.$('svg');
        await svg.screenshot({ path: path.join(OUTPUT, glyph.name + '.png'), omitBackground: true });
    }

    console.log('wrote', glyphs.length, 'glyphs to', OUTPUT);

    if (bSheet) {
        const cells = glyphs.map((g) => `<div class="cell"><div class="row">${[48, 32, 24, 16].map((s) => `<img src="data:image/png;base64,${fs.readFileSync(path.join(OUTPUT, g.name + '.png')).toString('base64')}" style="width:${s}px;height:${s}px">`).join('')}</div><div class="name ${g.folder}">${g.name}</div></div>`).join('');
        const html = `<html><body style="margin:0;background:#141518;color:#aaa;font:12px sans-serif"><style>.grid{display:flex;flex-wrap:wrap;gap:6px;padding:12px;width:1880px}.cell{width:180px;padding:8px;border:1px solid #262729}.row{display:flex;align-items:flex-end;gap:10px;height:52px}.name{margin-top:6px}.custom{color:#e8b86a}</style><div class="grid">${cells}</div></body></html>`;
        const sheetPage = await browser.newPage({ viewport: { width: 1904, height: 400 } });
        await sheetPage.setContent(html);
        await sheetPage.waitForTimeout(300);
        await sheetPage.screenshot({ path: SHEET, fullPage: true });
        console.log('wrote', SHEET);
    }

    await browser.close();
}

run().catch((error) => { console.error(error); process.exit(1); });
