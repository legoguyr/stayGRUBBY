import jpeg from "jpeg-js";
import { handler, type Dependencies } from "./handler.ts";
import { HEIGHT, PANEL, previewCard, WIDTH } from "./card.ts";

const id = "20000000-0000-0000-0000-000000000001";
function ok(value: unknown, message: string) { if (!value) throw new Error(message); }
function make(changes: Partial<Dependencies> = {}) {
  const logs: unknown[] = [];
  const run = handler({
    lookup: () => Promise.resolve({ title: "Shakshuka", bucket: "social-photos", path: "secret/path.jpg" }),
    photo: () => Promise.resolve(new Uint8Array(3)), render: () => Promise.resolve(new Uint8Array([1])), log: (e) => logs.push(e), ...changes,
  });
  return { logs, get: (query: string, method = "GET") => run(new Request("https://x.invalid/link-preview?" + query, { method })) };
}

Deno.test("text returns only the title and whether a photo exists", async () => {
  const response = await make().get(`kind=post&id=${id}&view=text`), body = await response.text();
  ok(body === '{"title":"Shakshuka","photo":true}', body);
  ok(response.headers.get("cache-control") === "public, max-age=300", "short cache");
});
Deno.test("private, unknown and malformed requests are the same uncached 404", async () => {
  const hidden = make({ lookup: () => Promise.resolve(null) });
  for (const [m, q] of [[hidden, `kind=post&id=${id}&view=text`], [hidden, `kind=recipe&id=${id}&view=image`], [make(), `kind=dish&id=${id}&view=text`],
    [make(), "kind=post&id=nope&view=text"], [make(), `kind=post&id=${id}`]] as const) {
    const response = await m.get(q);
    ok(response.status === 404 && response.headers.get("cache-control") === "no-store" && await response.text() === "", q);
  }
  ok((await make().get(`kind=post&id=${id}&view=text`, "POST")).status === 405, "read only");
});
Deno.test("no photo gives 404 and failures give 503 without logging what was asked", async () => {
  ok((await make({ lookup: () => Promise.resolve({ title: "Soup" }) }).get(`kind=post&id=${id}&view=image`)).status === 404, "no photo");
  const broken = make({ photo: () => Promise.reject(new Error("secret/path.jpg")) });
  ok((await broken.get(`kind=post&id=${id}&view=image`)).status === 503, "failure");
  ok(!JSON.stringify(broken.logs).includes("secret") && !JSON.stringify(broken.logs).includes(id), "redacted");
});
Deno.test("card keeps the brand panel and fills the rest with the photo, portrait or landscape", async () => {
  for (const [width, height] of [[720, 900], [1600, 900], [40, 40]]) {
    const data = new Uint8Array(width * height * 4);
    for (let i = 0; i < data.length; i += 4) { data[i] = 20; data[i + 1] = 140; data[i + 2] = 40; data[i + 3] = 255; }
    const card = jpeg.decode(await previewCard(new Uint8Array(jpeg.encode({ width, height, data }, 90).data)), { useTArray: true });
    ok(card.width === WIDTH && card.height === HEIGHT, "size");
    const near = (x: number, y: number, rgb: number[]) => rgb.every((v, k) => Math.abs(card.data[(y * WIDTH + x) * 4 + k] - v) < 14);
    ok(near(8, 8, [250, 243, 236]) && near(PANEL - 12, HEIGHT - 8, [250, 243, 236]), "cream panel");
    ok(near(PANEL + 12, 4, [20, 140, 40]) && near(WIDTH - 1, HEIGHT - 1, [20, 140, 40]), "photo to every edge");
    let red = 0;
    for (let i = 0; i < card.data.length; i += 4) if (card.data[i] > 220 && card.data[i + 1] < 40 && card.data[i + 2] < 40) red++;
    ok(red > 10_000, "wordmark painted");
  }
});
