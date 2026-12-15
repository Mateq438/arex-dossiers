-- Dossiers transit AREX : base de données Supabase

-- 1. Table des dossiers (un dossier = une ligne, ses champs dans "data")
create table if not exists public.dossiers (
  id          uuid primary key,
  data        jsonb not null default '{}'::jsonb,
  statut      text not null default 'cours',
  created_by  uuid default auth.uid() references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- 2. Sécurité : seuls les comptes @arex.re connectés lisent et modifient les dossiers
alter table public.dossiers enable row level security;

create or replace function public.is_arex() returns boolean
language sql stable as $$
  select coalesce(lower(auth.jwt() ->> 'email') like '%@arex.re', false)
$$;

drop policy if exists "arex lit"      on public.dossiers;
drop policy if exists "arex cree"     on public.dossiers;
drop policy if exists "arex modifie"  on public.dossiers;
drop policy if exists "arex supprime" on public.dossiers;
create policy "arex lit"      on public.dossiers for select to authenticated using (public.is_arex());
create policy "arex cree"     on public.dossiers for insert to authenticated with check (public.is_arex());
create policy "arex modifie"  on public.dossiers for update to authenticated using (public.is_arex()) with check (public.is_arex());
create policy "arex supprime" on public.dossiers for delete to authenticated using (public.is_arex());

-- 3. Inscription refusée pour toute adresse qui n'est pas @arex.re
create or replace function public.refuse_hors_arex() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if lower(new.email) not like '%@arex.re' then
    raise exception 'Inscription réservée aux adresses @arex.re';
  end if;
  return new;
end $$;

drop trigger if exists refuse_hors_arex on auth.users;
create trigger refuse_hors_arex before insert or update of email on auth.users
  for each row execute function public.refuse_hors_arex();

-- 4. Mise à jour en direct entre collègues
do $$ begin
  alter publication supabase_realtime add table public.dossiers;
exception when duplicate_object then null; end $$;
