import { handler, type Preview } from "./handler.ts";
import { previewCard } from "./card.ts";
// Deployed with verify_jwt=false: Messages, Instagram and other apps read previews without an account. The
// database function returns only what the owner shares publicly; see the link_preview migration.
const url = Deno.env.get("SUPABASE_URL") ?? "";
const admin = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const auth = { apikey: admin, Authorization: `Bearer ${admin}` };
Deno.serve(handler({
  lookup: async (kind, id) => {
    const response = await fetch(`${url}/rest/v1/rpc/link_preview`, {
      method: "POST", headers: { ...auth, "content-type": "application/json", "content-profile": "api" },
      body: JSON.stringify({ kind, target: id }), signal: AbortSignal.timeout(4000),
    });
    if (!response.ok) { await response.body?.cancel(); throw new Error("lookup_unavailable"); }
    return await response.json() as Preview | null;
  },
  photo: async (bucket, path) => {
    const response = await fetch(`${url}/storage/v1/object/${bucket}/${path.split("/").map(encodeURIComponent).join("/")}`,
      { headers: auth, signal: AbortSignal.timeout(6000) });
    if (!response.ok) { await response.body?.cancel(); throw new Error("photo_unavailable"); }
    return new Uint8Array(await response.arrayBuffer());
  },
  render: previewCard,
  log: (event) => console.info(JSON.stringify(event)),
}));
