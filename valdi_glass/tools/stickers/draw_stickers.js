// Runs in a page: draws the puffy stickers and the relief of each. See make_stickers.mjs.
const SIZE = 256;
/** Left free around a sticker, for its shadow. */
const MARGIN = 26;
const INK = '#1d1838';
const RIM = 9;

/** The art is drawn this many times as fine as the relief. */
const FINE = 2;

const canvas = (size = SIZE) => Object.assign(document.createElement('canvas'), { width: size, height: size });

/** The art of each, in a square from -100 to 100. */
const ART = {
  flower(c, { shape, circle }) {
    for (let i = 0; i < 6; i++) {
      c.save();
      c.rotate((i * Math.PI) / 3);
      shape('#ff7fa8', () => c.ellipse(0, -54, 32, 40, 0, 0, 7));
      c.restore();
    }
    circle('#ffd257', 0, 0, 29);
  },
  planet(c, { shape, circle, line }) {
    circle('#8d6bff', 0, 0, 62);
    c.save();
    c.beginPath();
    c.arc(0, 0, 59, 0, 7);
    c.clip();
    c.fillStyle = '#b79cff';
    c.fillRect(-70, -36, 140, 20);
    c.fillStyle = '#ff9fd0';
    c.fillRect(-70, 14, 140, 15);
    c.restore();
    c.rotate(-0.38);
    shape('#ffcf5a', () => {
      c.ellipse(0, 4, 98, 27, 0, 0.32, Math.PI - 0.32);
      c.ellipse(0, -4, 72, 15, 0, Math.PI - 0.5, 0.5, true);
    });
  },
  vase(c, { shape, line }) {
    shape('#4c7dff', () => {
      c.moveTo(-26, -86);
      c.lineTo(26, -86);
      c.bezierCurveTo(14, -52, 20, -42, 44, -20);
      c.bezierCurveTo(78, 14, 54, 78, 30, 88);
      c.lineTo(-30, 88);
      c.bezierCurveTo(-54, 78, -78, 14, -44, -20);
      c.bezierCurveTo(-20, -42, -14, -52, -26, -86);
    });
    line('#eaf1ff', 9, () => {
      c.moveTo(-54, 18);
      for (let i = 0; i <= 6; i++) c.lineTo(-54 + i * 18, i % 2 ? 40 : 18);
    });
  },
  perfume(c, { shape, box }) {
    box('#3b3357', -20, -92, 40, 34, 8);
    box('#ffdca6', -14, -60, 28, 20, 3);
    box('#ff9d4d', -58, -42, 116, 128, 22);
    box('#fff2dd', -34, 0, 68, 44, 8);
  },
  disc(c, { circle, line }) {
    circle('#2b2740', 0, 0, 88);
    line('#5a5480', 4, () => c.arc(0, 0, 70, 0.4, 2.2));
    line('#5a5480', 4, () => c.arc(0, 0, 58, 3.4, 5.4));
    circle('#ff6a3c', 0, 0, 34);
    circle('#fff1df', 0, 0, 9);
  },
  sun(c, { shape, circle }) {
    shape('#ffb02e', () => {
      for (let i = 0; i < 24; i++) {
        const r = i % 2 ? 66 : 94;
        c.lineTo(Math.sin((i * Math.PI) / 12) * r, -Math.cos((i * Math.PI) / 12) * r);
      }
    });
    circle('#ffe06b', 0, 0, 50);
  },
  cloud(c, { shape }) {
    shape('#bfe4ff', () => {
      c.moveTo(-56, 50);
      c.arc(-56, 14, 36, Math.PI / 2, Math.PI * 1.45);
      c.arc(-10, -18, 46, Math.PI * 1.1, Math.PI * 1.85);
      c.arc(52, 12, 38, Math.PI * 1.4, Math.PI * 0.5);
    });
  },
  bolt(c, { shape }) {
    shape('#ffe14d', () => {
      for (const [x, y] of [[20, -94], [-54, 12], [-8, 12], [-24, 94], [56, -20], [8, -20]]) c.lineTo(x, y);
    });
  },
  star(c, { shape }) {
    shape('#4fe0b5', () => {
      for (let i = 0; i < 10; i++) {
        const r = i % 2 ? 46 : 94;
        c.lineTo(Math.sin((i * Math.PI) / 5) * r, 6 - Math.cos((i * Math.PI) / 5) * r);
      }
    });
  },
  drop(c, { shape }) {
    shape('#39c5f4', () => {
      c.moveTo(0, -94);
      c.bezierCurveTo(20, -52, 62, -18, 62, 28);
      c.arc(0, 28, 62, 0, Math.PI);
      c.bezierCurveTo(-62, -18, -20, -52, 0, -94);
    });
  },
  citrus(c, { shape, circle }) {
    circle('#9bdc3c', 0, 0, 88);
    circle('#f6ffd9', 0, 0, 74);
    for (let i = 0; i < 8; i++) {
      c.save();
      c.rotate((i * Math.PI) / 4);
      shape('#c5ee5a', () => {
        c.moveTo(0, -12);
        c.lineTo(20, -56);
        c.quadraticCurveTo(0, -70, -20, -56);
      });
      c.restore();
    }
  },
  gem(c, { shape }) {
    const facet = (color, ...points) => shape(color, () => points.forEach(([x, y]) => c.lineTo(x, y)));
    facet('#ff8fd8', [-88, -22], [-46, -70], [-34, -22]);
    facet('#ffc1ec', [-46, -70], [46, -70], [34, -22], [-34, -22]);
    facet('#ff8fd8', [88, -22], [46, -70], [34, -22]);
    facet('#e457c0', [-88, -22], [-34, -22], [0, 82]);
    facet('#ff74d1', [-34, -22], [34, -22], [0, 82]);
    facet('#c93fb0', [88, -22], [34, -22], [0, 82]);
  },
};

function drawArt(name, fine) {
  const target = canvas(SIZE * fine);
  const c = target.getContext('2d');
  c.translate((SIZE * fine) / 2, (SIZE * fine) / 2);
  const scale = (fine * (SIZE / 2 - MARGIN - RIM)) / 100;
  c.scale(scale, scale);
  c.lineJoin = c.lineCap = 'round';
  const drawn = color => {
    c.fillStyle = color;
    c.fill();
    c.strokeStyle = INK;
    c.lineWidth = 7;
    c.stroke();
  };
  const shape = (color, path) => {
    c.beginPath();
    path();
    c.closePath();
    drawn(color);
  };
  ART[name](c, {
    shape,
    circle: (color, x, y, r) => shape(color, () => c.arc(x, y, r, 0, 7)),
    // It closes itself; closed again, it would leave a dot.
    box: (color, x, y, w, h, r) => {
      c.beginPath();
      c.roundRect(x, y, w, h, r);
      drawn(color);
    },
    line: (color, width, path) => {
      c.beginPath();
      path();
      c.strokeStyle = color;
      c.lineWidth = width;
      c.stroke();
    },
  });
  return target;
}

/** The art on the white it is cut out of. */
function cutOut(art, fine) {
  const size = SIZE * fine;
  const white = canvas(size);
  let c = white.getContext('2d');
  c.drawImage(art, 0, 0);
  c.globalCompositeOperation = 'source-in';
  c.fillStyle = '#fdfcff';
  c.fillRect(0, 0, size, size);
  const target = canvas(size);
  c = target.getContext('2d');
  for (let i = 0; i < 48; i++) c.drawImage(white, Math.cos((i * Math.PI) / 24) * RIM * fine, Math.sin((i * Math.PI) / 24) * RIM * fine);
  c.drawImage(art, 0, 0);
  return target;
}

/** How far each pixel is from the nearest one that is not `inside`, up to `most`. */
function depths(inside, most) {
  const out = new Float32Array(SIZE * SIZE);
  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      if (!inside[y * SIZE + x]) continue;
      let best = most * most;
      for (let dy = -most; dy <= most; dy++) {
        const row = y + dy;
        if (row < 0 || row >= SIZE || dy * dy >= best) continue;
        for (let dx = 0; dx * dx + dy * dy < best; dx++) {
          if (!inside[row * SIZE + x + dx] || !inside[row * SIZE + x - dx]) best = dx * dx + dy * dy;
        }
      }
      out[y * SIZE + x] = Math.sqrt(best);
    }
  }
  return out;
}

const blurred = (field, times) => {
  let from = field;
  for (let t = 0; t < times; t++) {
    const to = new Float32Array(from.length);
    for (let i = SIZE + 1; i < from.length - SIZE - 1; i++) {
      to[i] = (from[i] * 4 + (from[i - 1] + from[i + 1] + from[i - SIZE] + from[i + SIZE]) * 2 + from[i - SIZE - 1] + from[i - SIZE + 1] + from[i + SIZE - 1] + from[i + SIZE + 1]) / 16;
    }
    from = to;
  }
  return from;
};

/**
 * How the art bulges, as a picture: red and green are the way its face leans, right and down, and
 * blue how high it is. The whole of it is blown up, and each patch between its lines a little more.
 */
function relief(art) {
  const { data } = art.getContext('2d').getImageData(0, 0, SIZE, SIZE);
  const inside = new Uint8Array(SIZE * SIZE);
  const patch = new Uint8Array(SIZE * SIZE);
  for (let i = 0; i < inside.length; i++) {
    inside[i] = data[i * 4 + 3] > 128;
    patch[i] = inside[i] && data[i * 4] + data[i * 4 + 1] + data[i * 4 + 2] > 130;
  }
  const dome = (depth, r) => Math.sqrt(1 - (1 - Math.min(1, depth / r)) ** 2);
  const whole = depths(inside, 34);
  const parts = depths(patch, 15);
  const height = blurred(whole.map((d, i) => dome(d, 34) * 17 + dome(parts[i], 15) * 8), 5);
  const target = canvas();
  const c = target.getContext('2d');
  const image = c.createImageData(SIZE, SIZE);
  for (let y = 1; y < SIZE - 1; y++) {
    for (let x = 1; x < SIZE - 1; x++) {
      const i = y * SIZE + x;
      const gx = (height[i - 1] - height[i + 1]) / 2;
      const gy = (height[i - SIZE] - height[i + SIZE]) / 2;
      const long = Math.hypot(gx, gy, 1);
      image.data.set([128 + (127 * gx) / long, 128 + (127 * gy) / long, Math.min(255, height[i] * 10), 255], i * 4);
    }
  }
  for (let i = 0; i < SIZE * SIZE; i++) {
    if (image.data[i * 4 + 3] === 0) image.data.set([128, 128, 0, 255], i * 4);
  }
  c.putImageData(image, 0, 0);
  return target;
}

window.drawStickers = () =>
  Object.keys(ART).map(name => [
    name,
    cutOut(drawArt(name, FINE), FINE).toDataURL('image/png'),
    relief(drawArt(name, 1)).toDataURL('image/jpeg', 0.92),
  ]);
