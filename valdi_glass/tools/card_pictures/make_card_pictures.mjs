// node tools/card_pictures/make_card_pictures.mjs [--preview <dir>]
//
// Draws the cards and the wrappers of the packs (`valdi_tsx_app/src/packs`), creatures of our own
// invention, as SVG in Chromium. Writes them to `src/packs/cardPictures.ts` as JPEGs in `data:`
// URLs; with --preview, to PNGs in <dir>.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launchBrowser } from '../visual/smoke_lib.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const preview = process.argv[2] === '--preview' ? process.argv[3] : undefined;
const CARD = { width: 300, height: 420 };
const PACK = { width: 300, height: 450 };
const SCALE = 1.4;
const QUALITY = 84;

/** The same numbers on every run. */
function randoms(seed) {
  let s = seed;
  return () => {
    s = (s * 16807) % 2147483647;
    return s / 2147483647;
  };
}
const times = (n, draw) => Array.from({ length: n }, (_, i) => draw(i)).join('');
const star = (x, y, r, fill, opacity = 1) =>
  `<path d="M${x} ${y - r}Q${x} ${y} ${x + r} ${y}Q${x} ${y} ${x} ${y + r}Q${x} ${y} ${x - r} ${y}Q${x} ${y} ${x} ${y - r}Z" fill="${fill}" opacity="${opacity}"/>`;
const eyes = (left, right, y, r, ink) =>
  [left, right].map((x) => `<ellipse cx="${x}" cy="${y}" rx="${r * 0.86}" ry="${r}" fill="${ink}"/><circle cx="${x + r * 0.28}" cy="${y - r * 0.36}" r="${r * 0.34}" fill="#fff"/><circle cx="${x - r * 0.3}" cy="${y + r * 0.4}" r="${r * 0.16}" fill="#fff" opacity=".8"/>`).join('');

// Each creature is drawn about (0, 0), some 200 across.
const CREATURES = {
  // A sprout with ears of leaves.
  grove: `
    <path d="M-34 -52C-84 -122 -118 -96 -112 -58C-106 -28 -66 -22 -34 -40Z" fill="url(#a)"/><path d="M-42 -46Q-78 -66 -104 -80" stroke="#0a5a3c" stroke-width="4" fill="none" opacity=".5"/>
    <path d="M34 -52C84 -122 118 -96 112 -58C106 -28 66 -22 34 -40Z" fill="url(#a)"/><path d="M42 -46Q78 -66 104 -80" stroke="#0a5a3c" stroke-width="4" fill="none" opacity=".5"/>
    <path d="M0 -62C-6 -92 -26 -98 -30 -116C-4 -118 8 -100 4 -62Z" fill="#ffe27a"/>
    <ellipse cx="0" cy="8" rx="78" ry="72" fill="url(#b)"/><ellipse cx="0" cy="34" rx="50" ry="40" fill="#f6ffe0" opacity=".9"/>
    <ellipse cx="-34" cy="82" rx="20" ry="13" fill="url(#a)"/><ellipse cx="34" cy="82" rx="20" ry="13" fill="url(#a)"/>
    ${eyes(-28, 28, 2, 13, '#10352c')}<path d="M-9 22Q0 32 9 22" stroke="#10352c" stroke-width="4" fill="none" stroke-linecap="round"/>
    <circle cx="-50" cy="22" r="9" fill="#ff9aa2" opacity=".8"/><circle cx="50" cy="22" r="9" fill="#ff9aa2" opacity=".8"/>`,
  // A bird of the storm: its wings and tail are cut like lightning.
  storm: `
    <path d="M-30 0L-128 -72L-92 -20L-124 -14L-82 14L-104 34L-30 40Z" fill="url(#a)"/><path d="M30 0L128 -72L92 -20L124 -14L82 14L104 34L30 40Z" fill="url(#a)"/>
    <path d="M-8 60L-32 112L-8 98L-2 128L14 94L34 108L12 56Z" fill="#ffe45c"/>
    <path d="M0 -84C48 -84 58 -34 50 14C44 58 22 76 0 76C-22 76 -44 58 -50 14C-58 -34 -48 -84 0 -84Z" fill="url(#b)"/>
    <path d="M-6 -78L-34 -124L-4 -104L6 -134L14 -102L42 -114L16 -76Z" fill="#ffe45c"/>
    <path d="M0 -6C26 -6 32 26 24 48C16 66 -16 66 -24 48C-32 26 -26 -6 0 -6Z" fill="#f3f0ff" opacity=".92"/>
    ${eyes(-22, 22, -36, 13, '#1b1246')}<path d="M-11 -20L11 -20L0 -2Z" fill="#ffb23e"/>
    <path d="M6 6L-10 30L2 30L-6 52L14 24L2 24Z" fill="#6f58ff"/>`,
  // A whale that carries a sky.
  cosmos: `<g transform="translate(-16 2) scale(.86)">
    <path d="M84 6C112 -10 116 -40 104 -62C132 -56 146 -40 140 -20C160 -26 172 -10 168 8C142 2 122 22 92 30Z" fill="url(#a)" transform="translate(-26 -6)"/>
    <path d="M-112 6C-112 -52 -56 -74 4 -66C62 -58 92 -22 98 18C70 58 24 74 -26 70C-82 66 -112 44 -112 6Z" fill="url(#b)"/>
    <path d="M-108 22C-70 38 -10 40 40 20C28 56 0 70 -30 70C-78 66 -102 48 -108 22Z" fill="#dfe6ff" opacity=".9"/>
    ${times(5, (i) => `<path d="M${-88 + i * 22} ${36 + (i % 2) * 2}q4 14 ${8 + i * 2} 24" stroke="#8a97e8" stroke-width="3" fill="none" opacity=".6"/>`)}
    <path d="M-8 44C-6 78 16 96 40 96C40 72 28 52 14 38Z" fill="url(#a)"/>
    ${eyes(-66, -66, 2, 12, '#0c0f3a')}<circle cx="-50" cy="20" r="8" fill="#ff9ad5" opacity=".7"/>
    ${star(-10, -34, 13, '#fff6c8')}${star(28, -22, 8, '#fff')}${star(-38, -48, 7, '#fff')}${star(58, -2, 10, '#ffd6f4')}<circle cx="8" cy="-8" r="3" fill="#fff"/><circle cx="40" cy="8" r="2.4" fill="#fff"/>
    <path d="M-40 -72Q-46 -98 -66 -100M-40 -72Q-38 -102 -20 -108" stroke="#c9d4ff" stroke-width="6" fill="none" stroke-linecap="round"/></g>`,
  // A ram whose horns burn.
  ember: `
    <path d="M-44 -46C-92 -62 -118 -22 -100 8C-90 26 -66 20 -68 2C-70 -12 -84 -8 -82 0C-96 -22 -72 -40 -46 -24Z" fill="#ffd36a"/><path d="M44 -46C92 -62 118 -22 100 8C90 26 66 20 68 2C70 -12 84 -8 82 0C96 -22 72 -40 46 -24Z" fill="#ffd36a"/>
    <path d="M0 -136C14 -112 44 -108 36 -70C58 -82 56 -98 54 -108C78 -80 72 -48 48 -34L-48 -34C-72 -48 -78 -80 -54 -108C-56 -96 -58 -82 -36 -70C-44 -100 -8 -106 0 -136Z" fill="url(#a)"/>
    <path d="M0 -104C8 -88 24 -80 18 -52L-18 -52C-24 -78 -6 -84 0 -104Z" fill="#fff0a0"/>
    <path d="M-58 -40C-30 -62 30 -62 58 -40C74 0 52 56 28 78C12 92 -12 92 -28 78C-52 56 -74 0 -58 -40Z" fill="url(#b)"/>
    <path d="M-26 30C-10 18 10 18 26 30C30 56 14 78 0 78C-14 78 -30 56 -26 30Z" fill="#ffe9cf"/>
    ${eyes(-30, 30, 0, 13, '#3a0c08')}<path d="M-44 -22L-18 -14M44 -22L18 -14" stroke="#7a1a0c" stroke-width="6" stroke-linecap="round"/>
    <path d="M-8 40L8 40L0 50Z" fill="#7a1a0c"/><path d="M0 50V58M0 58Q-8 66 -14 60M0 58Q8 66 14 60" stroke="#7a1a0c" stroke-width="3.4" fill="none" stroke-linecap="round"/>
    <path d="M0 -34L10 -18L0 -4L-10 -18Z" fill="#fff0a0"/>`,
  // A jellyfish with a bell of glass.
  tide: `
    ${times(7, (i) => { const x = -60 + i * 20; return `<path d="M${x} 24C${x - 16} 52 ${x + 18} 74 ${x + (i - 3) * 5} ${104 + (i % 2) * 22}" stroke="url(#a)" stroke-width="${i % 2 ? 9 : 6}" fill="none" stroke-linecap="round"/>`; })}
    <path d="M-92 26C-104 -56 -52 -104 0 -104C52 -104 104 -56 92 26C80 40 66 16 50 30C36 42 24 18 0 32C-24 18 -36 42 -50 30C-66 16 -80 40 -92 26Z" fill="url(#b)"/>
    <path d="M-70 -18C-68 -58 -40 -84 -10 -88C-34 -70 -50 -46 -52 -14C-54 0 -70 -2 -70 -18Z" fill="#fff" opacity=".55"/>
    <circle cx="34" cy="-62" r="9" fill="#fff" opacity=".5"/><circle cx="54" cy="-38" r="5" fill="#fff" opacity=".5"/>
    ${eyes(-24, 24, -14, 13, '#06304a')}<path d="M-9 6Q0 15 9 6" stroke="#06304a" stroke-width="4" fill="none" stroke-linecap="round"/>
    <circle cx="-46" cy="6" r="8" fill="#ff9ad0" opacity=".75"/><circle cx="46" cy="6" r="8" fill="#ff9ad0" opacity=".75"/>
    <path d="M-24 -104L-14 -128L0 -110L14 -128L24 -104Z" fill="#ffe9a0"/>`,
};

const KINDS = {
  grove: { name: '叶萌', rare: '万叶之灵', pack: '森之低语', latin: 'WHISPERWOOD', type: '森', hp: 60, blow: '晨露', a: ['#6fe08a', '#0f9a5f'], b: ['#d9f99b', '#4cc26a'], sky: ['#0b4a3a', '#1f9c6a', '#c9f27a'] },
  storm: { name: '雷啾', rare: '裂空雷羽', pack: '裂空雷鸣', latin: 'THUNDERBREAK', type: '雷', hp: 70, blow: '电光俯冲', a: ['#8f7bff', '#3a22b8'], b: ['#c9bcff', '#6a4cf0'], sky: ['#120a3c', '#4527b0', '#ffd84a'] },
  cosmos: { name: '星宝鲸', rare: '银河巨鲸', pack: '星穹远航', latin: 'STARVOYAGE', type: '星', hp: 90, blow: '流星之歌', a: ['#7a6cf0', '#2b2a8c'], b: ['#6f86ff', '#2a2f9e'], sky: ['#070826', '#3a1f7a', '#f06ac8'] },
  ember: { name: '小炎角', rare: '熔冠炎王', pack: '熔火之心', latin: 'MOLTENCORE', type: '焰', hp: 80, blow: '熔岩冲撞', a: ['#ffb03a', '#f0341c'], b: ['#ff8a4a', '#c8261a'], sky: ['#2c0508', '#b3200f', '#ffb52e'] },
  tide: { name: '铃铃水母', rare: '深海歌姬', pack: '潮汐幻歌', latin: 'TIDESONG', type: '潮', hp: 60, blow: '泡泡和声', a: ['#9ff0ff', '#2a8be0'], b: ['#b9f6ff', '#3aa6ea'], sky: ['#04203f', '#0b6aa8', '#7af0e0'] },
};

const defs = ({ a, b, sky }) => `<defs>
  <linearGradient id="a" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${a[0]}"/><stop offset="1" stop-color="${a[1]}"/></linearGradient>
  <radialGradient id="b" cx=".38" cy=".25" r=".95"><stop stop-color="${b[0]}"/><stop offset="1" stop-color="${b[1]}"/></radialGradient>
  <radialGradient id="sky" cx=".5" cy=".42" r=".78"><stop stop-color="${sky[2]}"/><stop offset=".38" stop-color="${sky[1]}"/><stop offset="1" stop-color="${sky[0]}"/></radialGradient>
  <linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#fff3c0"/><stop offset=".45" stop-color="#e2a93a"/><stop offset=".7" stop-color="#fff0b0"/><stop offset="1" stop-color="#a86a12"/></linearGradient>
  <linearGradient id="silver" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#fff"/><stop offset=".5" stop-color="#aeb6c6"/><stop offset="1" stop-color="#eef2f8"/></linearGradient>
  <linearGradient id="dusk" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${sky[0]}" stop-opacity="0"/><stop offset="1" stop-color="${sky[0]}"/></linearGradient>
  <filter id="soft"><feGaussianBlur stdDeviation="9"/></filter><filter id="drop" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="7" stdDeviation="7" flood-color="${sky[0]}" flood-opacity=".65"/></filter></defs>`;

// Rays, sparks and motes about (cx, cy).
function sky(kind, seed, w, h, cx, cy, rays) {
  const random = randoms(seed);
  return `<rect width="${w}" height="${h}" fill="url(#sky)"/>
    <g opacity=".3">${times(rays, (i) => { const at = (i / rays) * 2 * Math.PI, half = (0.32 + 0.3 * random()) * (Math.PI / rays); const p = (t) => `${cx + 520 * Math.cos(t)} ${cy + 520 * Math.sin(t)}`; return `<path d="M${cx} ${cy}L${p(at - half)}L${p(at + half)}Z" fill="${KINDS[kind].sky[2]}"/>`; })}</g>
    ${times(46, () => star(random() * w, random() * h, 2 + random() ** 3 * 13, '#fff', 0.35 + random() * 0.6))}`;
}
const type = (kind, x, y, r) => `<circle cx="${x}" cy="${y}" r="${r}" fill="url(#b)" stroke="#fff" stroke-width="2"/><text x="${x}" y="${y + r * 0.38}" font-size="${r * 1.12}" text-anchor="middle" fill="#fff" stroke="${KINDS[kind].sky[0]}" stroke-width="3" paint-order="stroke">${KINDS[kind].type}</text>`;

function common(kind, seed) {
  const k = KINDS[kind];
  return `${defs(k)}<rect width="300" height="420" fill="url(#silver)"/><rect x="10" y="10" width="280" height="400" rx="12" fill="${k.b[0]}"/><rect x="10" y="10" width="280" height="400" rx="12" fill="url(#a)" opacity=".28"/>
    <text x="24" y="44" font-size="23" fill="${k.sky[0]}">${k.name}</text><text x="248" y="44" font-size="19" text-anchor="end" fill="${k.sky[0]}">HP ${k.hp}</text>${type(kind, 268, 37, 13)}
    <svg x="22" y="58" width="256" height="196" viewBox="22 58 256 196">${sky(kind, seed, 300, 420, 150, 160, 18)}<g transform="translate(150 158) scale(.78)" filter="url(#drop)">${CREATURES[kind]}</g></svg>
    <rect x="22" y="58" width="256" height="196" fill="none" stroke="url(#silver)" stroke-width="5"/>
    <rect x="22" y="268" width="256" height="106" rx="10" fill="#fff" opacity=".66"/>${type(kind, 46, 298, 12)}
    <text x="68" y="305" font-size="19" fill="${k.sky[0]}">${k.blow}</text><text x="264" y="306" font-size="21" text-anchor="end" fill="${k.sky[0]}">${k.hp / 2}</text>
    <path d="M34 326H266" stroke="${k.sky[1]}" opacity=".35"/><text x="34" y="352" font-size="12.5" fill="${k.sky[0]}" opacity=".8">住在${k.pack}里的小家伙，很怕生。</text>
    <text x="24" y="397" font-size="11" fill="${k.sky[0]}" opacity=".75">NEOVALDI · ${k.latin}</text><text x="276" y="397" font-size="11" text-anchor="end" fill="${k.sky[0]}" opacity=".75">● 普通</text>`;
}

function rare(kind, seed) {
  const k = KINDS[kind];
  return `${defs(k)}${sky(kind, seed, 300, 420, 150, 178, 26)}
    <circle cx="150" cy="176" r="112" fill="none" stroke="url(#gold)" stroke-width="3" opacity=".9"/><circle cx="150" cy="176" r="122" fill="none" stroke="url(#gold)" stroke-width="1.2" stroke-dasharray="3 7"/>
    <circle cx="150" cy="180" r="104" fill="${k.sky[2]}" opacity=".5" filter="url(#soft)"/>
    <g transform="translate(150 186) scale(1.12)" filter="url(#drop)">${CREATURES[kind]}</g>
    <rect y="262" width="300" height="158" fill="url(#dusk)"/>
    <text x="150" y="333" font-size="34" text-anchor="middle" fill="url(#gold)" stroke="${k.sky[0]}" stroke-width="7" paint-order="stroke" stroke-linejoin="round" letter-spacing="2">${k.rare}</text>
    <text x="150" y="354" font-size="11" text-anchor="middle" fill="#fff" letter-spacing="5" opacity=".9">${k.latin}</text>
    <g transform="translate(0 -4)">${type(kind, 44, 384, 12)}<text x="64" y="391" font-size="17" fill="#fff">${k.blow}·极</text><text x="262" y="393" font-size="23" text-anchor="end" fill="#fff">${k.hp * 3}</text></g>
    <text x="28" y="44" font-size="17" fill="#fff" stroke="${k.sky[0]}" stroke-width="4" paint-order="stroke">★ 传说</text><text x="272" y="45" font-size="20" text-anchor="end" fill="#fff" stroke="${k.sky[0]}" stroke-width="4" paint-order="stroke">HP ${k.hp * 4}</text>
    <rect x="6" y="6" width="288" height="408" rx="14" fill="none" stroke="url(#gold)" stroke-width="7"/><rect x="13" y="13" width="274" height="394" rx="9" fill="none" stroke="#fff" opacity=".5"/>`;
}

function wrapper(kind, seed) {
  const k = KINDS[kind];
  return `${defs(k)}${sky(kind, seed, 300, 450, 150, 226, 22)}
    <circle cx="150" cy="226" r="106" fill="${k.sky[2]}" opacity=".55" filter="url(#soft)"/><g transform="translate(150 232) scale(1.1)" filter="url(#drop)">${CREATURES[kind]}</g>
    <text x="150" y="80" font-size="15" text-anchor="middle" fill="#fff" letter-spacing="7">NEO CARDS</text>
    <text x="150" y="378" font-size="47" text-anchor="middle" fill="url(#gold)" stroke="${k.sky[0]}" stroke-width="10" paint-order="stroke" stroke-linejoin="round" letter-spacing="3">${k.pack}</text>
    <text x="150" y="402" font-size="12" text-anchor="middle" fill="#fff" letter-spacing="6">${k.latin} · 5 张</text>`;
}

const back = `${defs(KINDS.cosmos)}<rect width="300" height="420" fill="#1a1650"/><rect x="6" y="6" width="288" height="408" rx="14" fill="url(#sky)" stroke="url(#gold)" stroke-width="7"/>
  <g stroke="url(#gold)" fill="none" opacity=".85">${times(12, (i) => `<ellipse cx="150" cy="210" rx="108" ry="42" transform="rotate(${i * 15} 150 210)" stroke-width="1.3"/>`)}<circle cx="150" cy="210" r="114" stroke-width="3"/></g>
  ${star(150, 210, 54, '#fff3c0')}${star(150, 210, 30, '#fff')}<text x="150" y="374" font-size="15" text-anchor="middle" fill="#ffe9a8" letter-spacing="8">NEO CARDS</text>`;

const pictures = { back: { ...CARD, svg: back } };
Object.keys(KINDS).forEach((kind, i) => {
  pictures[`${kind}Common`] = { ...CARD, svg: common(kind, 11 + i * 7) };
  pictures[`${kind}Rare`] = { ...CARD, svg: rare(kind, 101 + i * 13) };
  pictures[`${kind}Pack`] = { ...PACK, svg: wrapper(kind, 501 + i * 17) };
});

const browser = await launchBrowser();
const context = await browser.newContext({ deviceScaleFactor: SCALE });
const page = await context.newPage();
const lines = [];
if (preview) mkdirSync(preview, { recursive: true });
for (const [name, { width, height, svg }] of Object.entries(pictures)) {
  await page.setViewportSize({ width, height });
  await page.setContent(`<style>*{margin:0}svg{display:block;font-family:'WenQuanYi Zen Hei';font-weight:700}</style><svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${svg}</svg>`);
  if (preview) {
    await page.screenshot({ path: join(preview, `${name}.png`) });
  } else {
    const bytes = await page.screenshot({ type: 'jpeg', quality: QUALITY });
    lines.push(`  ${name}: 'data:image/jpeg;base64,${bytes.toString('base64')}',`);
  }
}
await browser.close();
if (!preview) {
  writeFileSync(
    join(here, '../../valdi_tsx_app/src/packs/cardPictures.ts'),
    `/** The cards (300 by 420) and the wrappers (300 by 450) of the packs. Made by tools/card_pictures/make_card_pictures.mjs. */\nexport const CARD_PICTURES = {\n${lines.join('\n')}\n} as const;\n`,
  );
}
