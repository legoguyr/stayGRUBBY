import jpeg from "jpeg-js";
import { WORDMARK } from "./wordmark.ts";

export const WIDTH = 1200, HEIGHT = 630, PANEL = 420;
const CREAM = [0xfa, 0xf3, 0xec], RED = [0xf1, 0x06, 0x07];

/** Cream panel with the official wordmark beside the photo, which fills the rest (centered crop). */
export async function previewCard(photo: Uint8Array): Promise<Uint8Array<ArrayBuffer>> {
  const source = jpeg.decode(photo, { useTArray: true, formatAsRGBA: false, maxResolutionInMP: 12, maxMemoryUsageInMB: 128 });
  const out = new Uint8Array(WIDTH * HEIGHT * 4);
  for (let i = 0; i < out.length; i += 4) { out[i] = CREAM[0]; out[i + 1] = CREAM[1]; out[i + 2] = CREAM[2]; out[i + 3] = 255; }
  drawPhoto(source, out);
  await drawWordmark(out);
  return Uint8Array.from(jpeg.encode({ width: WIDTH, height: HEIGHT, data: out }, 82).data);
}

function drawPhoto(source: { width: number; height: number; data: Uint8Array }, out: Uint8Array) {
  const { width, height, data } = source, boxWidth = WIDTH - PANEL;
  const step = Math.min(width / boxWidth, height / HEIGHT);
  const left = (width - boxWidth * step) / 2, top = (height - HEIGHT * step) / 2;
  for (let y = 0; y < HEIGHT; y++) {
    const sy = clamp(top + (y + 0.5) * step - 0.5, height - 1), y0 = Math.floor(sy), y1 = Math.min(y0 + 1, height - 1), fy = sy - y0;
    for (let x = 0; x < boxWidth; x++) {
      const sx = clamp(left + (x + 0.5) * step - 0.5, width - 1), x0 = Math.floor(sx), x1 = Math.min(x0 + 1, width - 1), fx = sx - x0;
      const a = (y0 * width + x0) * 3, b = (y0 * width + x1) * 3, c = (y1 * width + x0) * 3, d = (y1 * width + x1) * 3;
      const at = (y * WIDTH + PANEL + x) * 4;
      for (let k = 0; k < 3; k++) {
        out[at + k] = (data[a + k] * (1 - fx) + data[b + k] * fx) * (1 - fy) + (data[c + k] * (1 - fx) + data[d + k] * fx) * fy + 0.5;
      }
    }
  }
}

async function drawWordmark(out: Uint8Array) {
  const packed = Uint8Array.from(atob(WORDMARK.data), (c) => c.charCodeAt(0));
  const bits = new Uint8Array(await new Response(new Blob([packed]).stream().pipeThrough(new DecompressionStream("deflate"))).arrayBuffer());
  const row = WORDMARK.width * 2 / 8;
  for (let i = row; i < bits.length; i++) bits[i] ^= bits[i - row];
  const bit = (x: number, y: number) => bits[y * row + (x >> 3)] >> (7 - (x & 7)) & 1;
  const left = (PANEL - WORDMARK.width) / 2, top = (HEIGHT - WORDMARK.height) / 2;
  for (let y = 0; y < WORDMARK.height; y++) {
    for (let x = 0; x < WORDMARK.width; x++) {
      const cover = (bit(2 * x, 2 * y) + bit(2 * x + 1, 2 * y) + bit(2 * x, 2 * y + 1) + bit(2 * x + 1, 2 * y + 1)) / 4, at = ((top + y) * WIDTH + left + x) * 4;
      for (let k = 0; k < 3; k++) out[at + k] = CREAM[k] * (1 - cover) + RED[k] * cover + 0.5;
    }
  }
}

function clamp(value: number, max: number) { return value < 0 ? 0 : value > max ? max : value; }
