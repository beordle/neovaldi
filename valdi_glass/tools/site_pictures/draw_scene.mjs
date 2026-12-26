// Draws a scene of `scenes.glsl` into the canvas of a page.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const source = readFileSync(fileURLToPath(new URL('scenes.glsl', import.meta.url)), 'utf8');
/** Pictures each scene is the average of. */
const PASSES = 6;

/** Runs in the page: the scene, `rise` of its width further up, `passes` times with the pixel moved about, averaged into its canvas. */
function draw({ source, scene, rise, width, height, passes }) {
  const gl = document.createElement('canvas').getContext('webgl2', { preserveDrawingBuffer: true });
  gl.canvas.width = width;
  gl.canvas.height = height;
  const program = gl.createProgram();
  const add = (type, text) => {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, text);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(program, shader);
  };
  add(gl.VERTEX_SHADER, '#version 300 es\nvoid main() { gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0, 1); }');
  add(gl.FRAGMENT_SHADER, source);
  gl.linkProgram(program);
  gl.useProgram(program);
  gl.viewport(0, 0, width, height);
  gl.uniform2f(gl.getUniformLocation(program, 'uSize'), width, height);
  gl.uniform1i(gl.getUniformLocation(program, 'uScene'), scene);
  gl.uniform1f(gl.getUniformLocation(program, 'uRise'), rise);
  const sum = new Float32Array(width * height * 4);
  const pixels = new Uint8Array(sum.length);
  for (let i = 0; i < passes; i++) {
    gl.uniform2f(gl.getUniformLocation(program, 'uShift'), (i + 0.5) / passes - 0.5, ((i * 0.618) % 1) - 0.5);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
    for (let k = 0; k < sum.length; k++) sum[k] += pixels[k];
  }
  const canvas = document.querySelector('canvas');
  canvas.width = width;
  canvas.height = height;
  const image = new ImageData(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width * 4; x++) {
      // A little grain keeps the soft slopes from banding.
      image.data[y * width * 4 + x] = sum[(height - 1 - y) * width * 4 + x] / passes + Math.random() - 0.5;
    }
  }
  canvas.getContext('2d').putImageData(image, 0, 0);
}

/** Draws scene number `scene` into the only canvas of `tab`, `width` by `height` pixels. */
export const drawScene = (tab, { scene, width, height, rise = 0 }) => tab.evaluate(draw, { source, scene, rise, width, height, passes: PASSES });
