// Supabase Edge Function: apple-revoke (S-89f, §8.2, TN3194)
// Deploy with Verify JWT ENABLED. Uses anon key + user JWT (NEVER service_role).

import { createClient } from "npm:@supabase/supabase-js@2.49.1";
import { importPKCS8, SignJWT } from "npm:jose@5.9.6";
import { handleAppleRevoke, type AppleRevokeEnv } from "./handler.ts";

function readEnv(): AppleRevokeEnv {
  return {
    appleTeamId: Deno.env.get("APPLE_TEAM_ID") ?? "",
    appleKeyId: Deno.env.get("APPLE_KEY_ID") ?? "",
    appleClientId: Deno.env.get("APPLE_CLIENT_ID") ?? "",
    applePrivateKey: (Deno.env.get("APPLE_PRIVATE_KEY") ?? "").replace(/\\n/g, "\n"),
  };
}

async function signAppleClientSecret(env: AppleRevokeEnv, nowSec: number): Promise<string> {
  const key = await importPKCS8(env.applePrivateKey, "ES256");
  return await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: env.appleKeyId })
    .setIssuer(env.appleTeamId)
    .setIssuedAt(nowSec)
    .setExpirationTime(nowSec + 300)
    .setAudience("https://appleid.apple.com")
    .setSubject(env.appleClientId)
    .sign(key);
}

Deno.serve((req: Request) => {
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

  return handleAppleRevoke(req, {
    getEnv: readEnv,
    getUserFromJwt: async (jwt: string) => {
      const client = createClient(supabaseUrl, supabaseAnonKey, {
        global: { headers: { Authorization: `Bearer ${jwt}` } },
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data, error } = await client.auth.getUser(jwt);
      if (error || !data?.user) return null;
      return {
        id: data.user.id,
        identities: data.user.identities,
      };
    },
    signAppleClientSecret,
    fetchFn: fetch,
    log: (msg: string) => console.log(msg),
  });
});
