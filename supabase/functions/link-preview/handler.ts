export type Preview = { title: string; bucket?: string; path?: string };
export type Dependencies = {
  lookup(kind: string, id: string): Promise<Preview | null>;
  photo(bucket: string, path: string): Promise<Uint8Array>;
  render(photo: Uint8Array): Promise<Uint8Array<ArrayBuffer>>;
  log(event: Record<string, string>): void;
};
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const MAX_PHOTO = 2_097_152;
// Five minutes bounds how long a title or photo outlives being made private. Misses are never cached, so an
// item shared seconds after it was posted previews correctly.
const FOUND = "public, max-age=300", MISS = "no-store";

/** Signed-out read behind shared-link previews. Every "no" is the same 404; the database decides what is public. */
export function handler(deps: Dependencies) {
  return async (request: Request): Promise<Response> => {
    const none = () => new Response(null, { status: 404, headers: { "cache-control": MISS } });
    if (request.method !== "GET") return new Response(null, { status: 405, headers: { allow: "GET", "cache-control": MISS } });
    const query = new URL(request.url).searchParams, kind = query.get("kind") ?? "", id = query.get("id") ?? "", view = query.get("view") ?? "";
    if (!["post", "recipe", "post_recipe"].includes(kind) || !UUID.test(id) || !["text", "image"].includes(view)) return none();
    try {
      const item = await deps.lookup(kind, id);
      if (!item) return none();
      const hasPhoto = Boolean(item.bucket && item.path);
      if (view === "text") return Response.json({ title: item.title, photo: hasPhoto }, { headers: { "cache-control": FOUND } });
      if (!hasPhoto) return none();
      const photo = await deps.photo(item.bucket!, item.path!);
      if (photo.byteLength > MAX_PHOTO) return none();
      return new Response(await deps.render(photo), { headers: { "content-type": "image/jpeg", "cache-control": FOUND, "x-content-type-options": "nosniff" } });
    } catch {
      deps.log({ event: "link_preview_failed", view }); // Never the ID, title or path.
      return new Response(null, { status: 503, headers: { "cache-control": MISS } });
    }
  };
}
