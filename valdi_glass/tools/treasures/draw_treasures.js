// Runs in a page: draws the art and the relief of the treasures. See make_treasure_pictures.mjs.
// Every one is drawn in units of which 100 is half the width of the thing; the thing takes FILLS of
// the picture, as in effects/minted.
const FILLS = 0.8;
const SIZE = 512;
const TAU = Math.PI * 2;

function surface(width, height) {
  const canvas = Object.assign(document.createElement('canvas'), { width, height });
  const c = canvas.getContext('2d');
  c.translate(width / 2, height / 2);
  const unit = (width * FILLS) / 200;
  c.scale(unit, unit);
  c.lineJoin = c.lineCap = 'round';
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  return { canvas, c };
}

/** Letters round a circle: the top half reads from outside, the bottom half too. */
function round(c, text, radius, middle, step, inward = false) {
  [...text].forEach((letter, i) => {
    const at = middle + (inward ? -1 : 1) * (i - (text.length - 1) / 2) * step;
    c.save();
    c.rotate(at);
    c.translate(0, -radius);
    if (inward) c.rotate(Math.PI);
    c.fillText(letter, 0, 0);
    c.restore();
  });
}

/**
 * Cells of enamel between walls of metal. A cell is a path with its colour; later ones cover earlier
 * ones, and every one has a wall round it. One with a `within` ends at that path.
 */
function cloisonne(width, height, wall, cells, struck, back) {
  const art = surface(width, height);
  const metal = surface(width, height);
  for (const { path, color, within } of cells) {
    for (const { c } of [art, metal]) {
      c.save();
      if (within) {
        c.beginPath();
        within(c);
        c.clip();
      }
      c.beginPath();
      path(c);
    }
    art.c.fillStyle = color(art.c);
    art.c.fill();
    metal.c.fillStyle = '#000';
    metal.c.fill();
    if (wall > 0) {
      art.c.globalCompositeOperation = 'destination-out';
      art.c.lineWidth = metal.c.lineWidth = wall;
      metal.c.strokeStyle = '#fff';
      art.c.stroke();
      metal.c.stroke();
    }
    art.c.restore();
    metal.c.restore();
  }
  // What is struck on top of it all: bare metal, standing up.
  for (const [target, isArt] of [[art.c, true], [metal.c, false]]) {
    target.save();
    target.globalCompositeOperation = isArt ? 'destination-out' : 'source-over';
    target.fillStyle = target.strokeStyle = '#fff';
    struck(target);
    target.restore();
  }
  const behind = surface(width, height);
  behind.c.fillStyle = behind.c.strokeStyle = '#fff';
  back(behind.c);
  return { art: art.canvas.toDataURL('image/webp', 0.93), relief: reliefOf(metal.canvas, behind.canvas) };
}

/** Red of the one and green of the other, their edges drawn out into slopes. */
function reliefOf(front, back) {
  const { width, height } = front;
  const read = (canvas, blur) => {
    const soft = Object.assign(document.createElement('canvas'), { width, height });
    const c = soft.getContext('2d');
    c.fillStyle = '#000';
    c.fillRect(0, 0, width, height);
    c.filter = `blur(${blur}px)`;
    c.drawImage(canvas, 0, 0);
    return c.getImageData(0, 0, width, height).data;
  };
  const out = Object.assign(document.createElement('canvas'), { width, height });
  const c = out.getContext('2d');
  const image = c.createImageData(width, height);
  const [f, b] = [read(front, 1.5), read(back, 1.5)];
  for (let i = 0; i < f.length; i += 4) {
    image.data[i] = f[i];
    image.data[i + 1] = b[i];
    image.data[i + 3] = 255;
  }
  c.putImageData(image, 0, 0);
  return out.toDataURL('image/png');
}

const plain = value => () => value;
const down = (from, to, top, bottom) => c => {
  const g = c.createLinearGradient(0, top, 0, bottom);
  g.addColorStop(0, from);
  g.addColorStop(1, to);
  return g;
};
const disc = (x, y, r) => c => c.arc(x, y, r, 0, TAU);
/** Everything under a line, which says how low it is at `x`. */
const under = line => c => {
  for (let x = -100; x <= 100; x += 2) c.lineTo(x, line(x));
  c.lineTo(100, 110);
  c.lineTo(-100, 110);
  c.closePath();
};
/** The wall of `path`, over what ends at it. */
const wallOf = (c, path) => {
  c.lineWidth = 2.6;
  c.beginPath();
  path(c);
  c.stroke();
};

const TREASURES = {
  /** The first morning of a site: a sun over the sea, and its rays to the rim. */
  dawn() {
    const inner = 66;
    const cells = [{ path: disc(0, 0, 91), color: plain('#0d2350') }, { path: disc(0, 0, inner), color: plain('#143a78') }];
    for (let i = 0; i < 24; i++) {
      const [a, b] = [(i / 24) * TAU, ((i + 1) / 24) * TAU];
      cells.push({
        path: c => {
          c.moveTo(0, 12);
          c.arc(0, 0, inner, a, b);
          c.closePath();
        },
        color: plain(i % 2 ? '#e2573b' : '#f5a13a'),
      });
    }
    cells.push({ path: disc(0, 12, 25), color: plain('#ffe39a') });
    [['#1c6fb0', 14, 0, 4], ['#15508f', 28, 2, 4.5], ['#0f3570', 43, 4, 5]].forEach(([color, y, phase, high]) =>
      cells.push({ path: under(x => y + Math.sin(x / 9 + phase) * high), within: disc(0, 0, inner), color: plain(color) }),
    );
    return cloisonne(SIZE, SIZE, 2.6, cells, c => {
      wallOf(c, disc(0, 0, inner));
      c.font = 'bold 13px "Liberation Serif", serif';
      round(c, 'FIRST LIGHT', 78.5, 0, 0.165);
      round(c, 'MMXXVI', 78.5, Math.PI, 0.175, true);
      [-1.3, 1.3].forEach(a => {
        c.beginPath();
        c.arc(Math.sin(a) * 78.5, -Math.cos(a) * 78.5, 2.6, 0, TAU);
        c.fill();
      });
    }, backOf('FIRST LIGHT', 'No. 0128', '2026.12.27'));
  },
  /** A hundred days: ranges behind ranges under a moon. */
  ridge() {
    const hexagon = r => c => {
      for (let i = 0; i < 6; i++) c.lineTo(Math.sin((i / 6) * TAU + TAU / 12) * r, -Math.cos((i / 6) * TAU + TAU / 12) * r);
      c.closePath();
    };
    const jagged = (seed, base, high) => under(x => base - high * (0.55 * Math.abs(Math.sin(x / 23 + seed)) + 0.45 * Math.abs(Math.sin(x / 11 + seed * 2.3))));
    const cells = [
      { path: hexagon(84), color: down('#1b1450', '#6d3f9c', -72, 40) },
      { path: disc(22, -32, 17), color: plain('#fff0c9') },
      { path: jagged(0.4, 12, 34), within: hexagon(84), color: plain('#7a56b8') },
      { path: jagged(2.1, 32, 36), within: hexagon(84), color: plain('#45329a') },
      { path: jagged(3.7, 58, 34), within: hexagon(84), color: plain('#1d1a5c') },
    ];
    return cloisonne(SIZE, SIZE, 2.6, cells, c => {
      wallOf(c, hexagon(84));
      [[-40, -44, 2.6], [-18, -56, 1.8], [-52, -20, 1.8], [52, -14, 2], [-6, -34, 1.6]].forEach(([x, y, r]) => {
        c.beginPath();
        for (let i = 0; i < 8; i++) c.lineTo(x + Math.sin((i / 8) * TAU) * (i % 2 ? r : r * 2.6), y - Math.cos((i / 8) * TAU) * (i % 2 ? r : r * 2.6));
        c.fill();
      });
      c.font = 'bold 13px "Liberation Serif", serif';
      c.fillText('ONE HUNDRED DAYS', 0, 60, 84);
    }, backOf('100 DAYS', 'No. 0046', '2026.12.27'));
  },
  /** Built together: leaves of one tree, on a shield. */
  grove() {
    const shield = r => c => {
      const k = r / 100;
      c.moveTo(-82 * k, -84 * k);
      c.quadraticCurveTo(0, -96 * k, 82 * k, -84 * k);
      c.bezierCurveTo(88 * k, 10 * k, 60 * k, 70 * k, 0, 98 * k);
      c.bezierCurveTo(-60 * k, 70 * k, -88 * k, 10 * k, -82 * k, -84 * k);
      c.closePath();
    };
    const cells = [
      { path: shield(92), color: down('#0c4a45', '#0a2b38', -80, 90) },
      { path: shield(74), color: down('#f3ead2', '#d8c79f', -70, 70) },
    ];
    const leaf = (x, y, angle, long, color) =>
      cells.push({
        path: c => {
          const [cs, sn] = [Math.cos(angle), Math.sin(angle)];
          const at = (u, v) => [x + (u * cs - v * sn) * long, y + (u * sn + v * cs) * long];
          c.moveTo(...at(0, 0));
          c.quadraticCurveTo(...at(0.5, 0.42), ...at(1, 0));
          c.quadraticCurveTo(...at(0.5, -0.42), ...at(0, 0));
        },
        color: plain(color),
      });
    [[0, 34], [0, 16], [0, -2], [0, -20]].forEach(([x, y], i) => {
      const long = 44 - i * 4;
      leaf(x, y, -0.55, long, ['#0f7a5c', '#1c9a6c', '#55b86b', '#a5cc5e'][i]);
      leaf(x, y, Math.PI + 0.55, long, ['#0b6a5e', '#15876a', '#3fa86c', '#86c062'][i]);
    });
    leaf(0, -26, -Math.PI / 2, 32, '#f0b63c');
    return cloisonne(SIZE, SIZE, 2.6, cells, c => {
      c.lineWidth = 4;
      c.beginPath();
      c.moveTo(0, 56);
      c.lineTo(0, -28);
      c.stroke();
    }, backOf('MADE TOGETHER', 'No. 0007', '2026.12.27'));
  },
  /** The card of a member: black, with fine lines worked into it, and its letters standing out. */
  card() {
    const [width, height] = [820, 517];
    const tall = (100 * height) / width;
    const black = c => {
      const g = c.createLinearGradient(-100, -tall, 100, tall);
      g.addColorStop(0, '#17171b');
      g.addColorStop(1, '#0a0a0d');
      return g;
    };
    const cells = [{ path: c => c.rect(-130, -90, 260, 180), color: black }];
    return cloisonne(width, height, 0, cells, c => {
      // Rosettes, as on a banknote.
      c.lineWidth = 0.34;
      for (let k = 0; k < 13; k++) {
        c.beginPath();
        for (let i = 0; i <= 360; i++) {
          const a = (i / 360) * TAU;
          const r = 30 + k * 2.6 + 6.5 * Math.sin(a * 9 + k * 0.42);
          c.lineTo(52 + Math.cos(a) * r, 2 + Math.sin(a) * r);
        }
        c.stroke();
      }
      c.textAlign = 'left';
      c.font = 'bold 13px "Liberation Serif", serif';
      c.fillText('ATELIER', -88, -41);
      c.font = '5px "Liberation Sans", sans-serif';
      c.fillText('M E M B E R', -87.5, -30);
      c.font = 'bold 8.6px "Liberation Sans", sans-serif';
      c.fillText('LIN  XIAO', -88, 42);
      c.font = '5px "Liberation Sans", sans-serif';
      c.fillText('SINCE 2026   No. 000128', -88, 51.5);
      // The chip.
      c.beginPath();
      c.roundRect(-88, -14, 27, 21, 4);
      c.fill();
    }, c => {
      c.lineWidth = 0.6;
      c.strokeRect(-88, -50, 176, 100);
      c.font = 'bold 15px "Liberation Serif", serif';
      c.fillText('ATELIER', 0, -14);
      c.font = '6px "Liberation Sans", sans-serif';
      c.fillText('ONE OF ONE THOUSAND', 0, 4);
      c.fillText('No. 000128', 0, 16);
    });
  },
};

/** The back of a badge: what it is for, which one, and since when. */
const backOf = (what, number, when) => c => {
  c.lineWidth = 1.6;
  c.beginPath();
  c.arc(0, 0, 66, 0, TAU);
  c.stroke();
  for (let i = 0; i < 48; i++) {
    c.save();
    c.rotate((i / 48) * TAU);
    c.fillRect(-0.7, -62, 1.4, i % 4 ? 4 : 8);
    c.restore();
  }
  c.font = 'bold 13px "Liberation Serif", serif';
  c.fillText(what, 0, -17, 96);
  c.font = 'bold 19px "Liberation Serif", serif';
  c.fillText(number, 0, 4);
  c.font = '11px "Liberation Serif", serif';
  c.fillText(when, 0, 24);
};

/** What is engraved in a block of crystal: the address of the site in it and the day it went up, on one line. */
function engraving(line) {
  const [width, height] = [600, 840];
  const canvas = Object.assign(document.createElement('canvas'), { width, height });
  const c = canvas.getContext('2d');
  c.fillStyle = '#fff';
  c.textAlign = 'center';
  c.font = 'bold 23px "Liberation Serif", serif';
  c.fillText(line, width / 2, height - 30);
  return { art: canvas.toDataURL('image/webp', 0.9) };
}

window.drawTreasures = () => [
  ...Object.entries(TREASURES).map(([name, draw]) => [name, draw()]),
  ['haldenLine', engraving('HALDEN.SITE  ·  EST. 2026.12.27')],
  ['citroLine', engraving('CITRO.SITE  ·  EST. 2026.11.08')],
  ['noctLine', engraving('NOCT.SITE  ·  EST. 2026.09.30')],
];
