// Deletes the signed in person's account (Google Play account deletion rule).
// Called from Settings > Delete account with the person's own token. Steps:
//   1. delete_my_account() as that person: erases the books only they use,
//      hands shared books on, leaves every book, wipes name and phone;
//   2. removes the erased books' files from the receipts bucket;
//   3. soft deletes the auth user, so the email is gone and sign in is
//      impossible, while old records in shared books keep a valid author.
// The gateway checks the token (verify_jwt on, the default).
import { createClient } from "jsr:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

// Every file under a folder, at any depth. Storage lists one level at a time;
// entries without an id are sub folders.
async function filesUnder(bucket: string, prefix: string): Promise<string[]> {
  const out: string[] = [];
  for (let offset = 0; ; offset += 1000) {
    const { data, error } = await admin.storage.from(bucket).list(prefix, { limit: 1000, offset });
    if (error) throw new Error(`list ${prefix}: ${error.message}`);
    for (const o of data ?? []) {
      const path = `${prefix}/${o.name}`;
      if (o.id) out.push(path);
      else out.push(...(await filesUnder(bucket, path)));
    }
    if (!data || data.length < 1000) break;
  }
  return out;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "POST only" });

  const asUser = createClient(url, anonKey, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    auth: { persistSession: false },
  });
  const { data: who, error: whoErr } = await asUser.auth.getUser();
  if (whoErr || !who.user) return reply(401, { error: "Sign in first" });
  const userId = who.user.id;

  const { data: erased, error: rpcErr } = await asUser.rpc("delete_my_account");
  if (rpcErr) {
    console.error("delete_my_account", userId, rpcErr.message);
    return reply(500, { error: "Could not delete the records" });
  }

  let removed = 0;
  try {
    for (const space of (erased as string[] | null) ?? []) {
      const paths = await filesUnder("receipts", space);
      for (let i = 0; i < paths.length; i += 100) {
        const { error } = await admin.storage.from("receipts").remove(paths.slice(i, i + 100));
        if (error) throw new Error(error.message);
      }
      removed += paths.length;
    }
  } catch (e) {
    // The records are already gone; report it and still close the account.
    console.error("receipts clean up", userId, String(e));
  }

  const { error: delErr } = await admin.auth.admin.deleteUser(userId, true);
  if (delErr) {
    console.error("deleteUser", userId, delErr.message);
    return reply(500, { error: "Could not close the sign in" });
  }
  return reply(200, { ok: true, books_erased: ((erased as string[] | null) ?? []).length, files_removed: removed });
});
