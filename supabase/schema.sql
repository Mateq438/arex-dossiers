-- Dossiers transit AREX : base de données Supabase

-- 1. Profils : rôle et validation de chaque compte
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  email       text not null,
  role        text not null default 'user' check (role in ('admin', 'user')),
  approved    boolean not null default false,
  created_at  timestamptz not null default now()
);
alter table public.profiles enable row level security;

create or replace function public.is_approved() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select approved from public.profiles where id = auth.uid()), false)
$$;
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select approved and role = 'admin' from public.profiles where id = auth.uid()), false)
$$;

drop policy if exists "voir son profil ou admin" on public.profiles;
drop policy if exists "admin modifie"            on public.profiles;
drop policy if exists "admin supprime"           on public.profiles;
create policy "voir son profil ou admin" on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
create policy "admin modifie"  on public.profiles for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admin supprime" on public.profiles for delete to authenticated using (public.is_admin() and id <> auth.uid());

-- Nouveau compte : @arex.re validé d'office ; autres adresses en attente d'un admin.
-- Le tout premier compte devient administrateur.
create or replace function public.nouveau_profil() returns trigger
language plpgsql security definer set search_path = public as $$
declare premier boolean;
begin
  select not exists (select 1 from public.profiles) into premier;
  insert into public.profiles (id, email, role, approved)
  values (new.id, lower(new.email),
          case when premier then 'admin' else 'user' end,
          premier or lower(new.email) like '%@arex.re');
  return new;
end $$;
drop trigger if exists nouveau_profil on auth.users;
create trigger nouveau_profil after insert on auth.users
  for each row execute function public.nouveau_profil();

-- 2. Dossiers (un dossier = une ligne, ses champs dans "data")
create table if not exists public.dossiers (
  id          uuid primary key,
  data        jsonb not null default '{}'::jsonb,
  statut      text not null default 'cours',
  created_by  uuid default auth.uid() references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
alter table public.dossiers enable row level security;

drop policy if exists "valide lit"      on public.dossiers;
drop policy if exists "valide cree"     on public.dossiers;
drop policy if exists "valide modifie"  on public.dossiers;
drop policy if exists "valide supprime" on public.dossiers;
create policy "valide lit"      on public.dossiers for select to authenticated using (public.is_approved());
create policy "valide cree"     on public.dossiers for insert to authenticated with check (public.is_approved());
create policy "valide modifie"  on public.dossiers for update to authenticated using (public.is_approved()) with check (public.is_approved());
create policy "valide supprime" on public.dossiers for delete to authenticated using (public.is_approved());

-- 3. Mise à jour en direct entre collègues
do $$ begin
  alter publication supabase_realtime add table public.dossiers;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.profiles;
exception when duplicate_object then null; end $$;

-- 4. Fonctions : la création de profil ne s'appelle pas depuis l'API ; les tests de droits seulement par un compte connecté
revoke execute on function public.nouveau_profil() from public, anon, authenticated;
revoke execute on function public.is_admin() from public, anon;
revoke execute on function public.is_approved() from public, anon;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.is_approved() to authenticated;
