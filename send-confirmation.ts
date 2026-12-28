// Supabase Edge Function. Secrets: RESEND_API_KEY, HOOK_SECRET, FROM_EMAIL
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
Deno.serve(async (req) => {
  if (req.headers.get("x-hook-secret") !== Deno.env.get("HOOK_SECRET")) return new Response("No", { status: 401 });
  const { record: b, old_record: old } = await req.json();
  if (b.status !== "confirmed" || (old?.status === "confirmed" && old.at === b.at)) return new Response("Skipped");
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: s } = await db.from("profiles").select().eq("id", b.student).single();
  const when = new Date(b.at).toLocaleString("en-AU", { timeZone: "Australia/Adelaide", dateStyle: "full", timeStyle: "short" });
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${Deno.env.get("RESEND_API_KEY")}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from: Deno.env.get("FROM_EMAIL"), to: s.email, subject: "Your lesson is confirmed",
      text: `Hi ${s.name},\n\nYour lesson on ${when} is confirmed.\nClasses: ${b.classes}\nPrice: $${b.price}\nPick-up: ${b.pickup}\n\nD R Y Driving School` }),
  });
  return new Response(await res.text(), { status: res.status });
});
