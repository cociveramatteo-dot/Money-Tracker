-- S-92h · Tabella diritti di prova/acquisto e RPC report_trial_start
-- Identico a .cantiere/progetto-s92-prova-acquisto.md §9.2
-- Eseguire in Supabase Dashboard -> SQL Editor (S-92q4).

create table if not exists public.mt_entitlements (
  user_id            uuid primary key references auth.users(id) on delete cascade,
  trial_started_at   timestamptz,
  purchase_store     text check (purchase_store in ('apple','google','grant')),
  purchase_ref       text unique,          -- Apple originalTransactionId | Google orderId | 'grant:<testo>'
  purchase_token_sha text unique,          -- solo Google: sha256 hex del purchaseToken (mai il token in chiaro)
  purchased_at       timestamptz,
  revoked_at         timestamptz,
  environment        text check (environment in ('production','sandbox')),
  updated_at         timestamptz not null default now()
);
alter table public.mt_entitlements enable row level security;
revoke all on public.mt_entitlements from anon, authenticated;
grant select on public.mt_entitlements to authenticated;
create policy "mt_entitlements_select_own" on public.mt_entitlements
  for select to authenticated using (user_id = auth.uid());
-- nessuna policy insert/update/delete: scrivono solo le Edge Function (service role) e la RPC qui sotto

create or replace function public.report_trial_start(p_started timestamptz)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare v timestamptz;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_started is null then raise exception 'invalid'; end if;
  -- si accetta solo un inizio nel passato recente: un client può solo ACCORCIARE la propria prova
  p_started := least(greatest(p_started, now() - interval '400 days'), now());
  insert into public.mt_entitlements(user_id, trial_started_at) values (auth.uid(), p_started)
  on conflict (user_id) do update
    set trial_started_at = least(coalesce(public.mt_entitlements.trial_started_at, excluded.trial_started_at), excluded.trial_started_at),
        updated_at = now()
  returning trial_started_at into v;
  return v;
end $$;
revoke all on function public.report_trial_start(timestamptz) from public, anon;
grant execute on function public.report_trial_start(timestamptz) to authenticated;
