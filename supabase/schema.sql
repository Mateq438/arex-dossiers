-- Dossiers transit AREX : base de données Supabase
-- Les tables sont préfixées arex_ et hébergées dans le projet Supabase « mon-portefeuille »
-- (aqohovqpwhqvtetnbati), à côté des tables de l'appli mon-portefeuille, sans les toucher.
-- Pour tout recréer dans un projet vide : exécuter ce fichier dans l'éditeur SQL.

create table if not exists public.arex_profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  nom text, poste text,
  role text not null default 'user' check (role in ('admin','user','lecture')),   -- admin / Agent / Lecture seule
  approved boolean not null default false,
  derniere_connexion timestamptz,
  created_at timestamptz not null default now()
);
alter table public.arex_profiles enable row level security;

create or replace function public.arex_is_approved() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select approved from public.arex_profiles where id = auth.uid()), false) $$;
create or replace function public.arex_is_admin() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select approved and role = 'admin' from public.arex_profiles where id = auth.uid()), false) $$;
create or replace function public.arex_is_editor() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select approved and role in ('admin','user') from public.arex_profiles where id = auth.uid()), false) $$;

create policy "arex voir profils" on public.arex_profiles for select to authenticated
  using (id = auth.uid() or public.arex_is_admin() or (public.arex_is_approved() and approved));
create policy "arex admin modifie" on public.arex_profiles for update to authenticated using (public.arex_is_admin()) with check (public.arex_is_admin());
create policy "arex admin supprime" on public.arex_profiles for delete to authenticated using (public.arex_is_admin() and id <> auth.uid());

-- Le site appelle arex_rejoindre() à la première connexion : le premier compte devient admin,
-- les adresses @arex.re sont validées d'office, les autres attendent un admin.
create or replace function public.arex_rejoindre() returns void language plpgsql security definer set search_path = public as $$
declare premier boolean; em text := lower(coalesce(auth.jwt() ->> 'email', ''));
begin
  if auth.uid() is null then raise exception 'Non connecté'; end if;
  select not exists (select 1 from public.arex_profiles) into premier;
  insert into public.arex_profiles (id, email, role, approved)
  values (auth.uid(), em, case when premier then 'admin' else 'user' end, premier or em like '%@arex.re')
  on conflict (id) do nothing;
end $$;
create or replace function public.arex_maj_mon_profil(p_nom text) returns void language sql security definer set search_path = public as $$
  update public.arex_profiles set nom = nullif(trim(p_nom), '') where id = auth.uid() $$;
create or replace function public.arex_vu() returns void language sql security definer set search_path = public as $$
  update public.arex_profiles set derniere_connexion = now() where id = auth.uid() $$;

create table if not exists public.arex_dossiers (
  id uuid primary key, data jsonb not null default '{}'::jsonb, statut text not null default 'cours',
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.arex_dossiers enable row level security;
create policy "arex lit dossiers" on public.arex_dossiers for select to authenticated using (public.arex_is_approved());
create policy "arex cree dossiers" on public.arex_dossiers for insert to authenticated with check (public.arex_is_editor());
create policy "arex modifie dossiers" on public.arex_dossiers for update to authenticated using (public.arex_is_editor()) with check (public.arex_is_editor());
create policy "arex supprime dossiers" on public.arex_dossiers for delete to authenticated using (public.arex_is_editor());
create unique index if not exists arex_dossiers_numero_unique on public.arex_dossiers (upper(data ->> 'dossier')) where coalesce(data ->> 'dossier','') <> '';

create table if not exists public.arex_historique (
  id bigint generated always as identity primary key, dossier_id uuid not null, dossier text, action text not null,
  details jsonb not null default '{}'::jsonb, user_id uuid default auth.uid(), user_email text default lower(auth.jwt() ->> 'email'),
  at timestamptz not null default now()
);
create index if not exists arex_historique_idx on public.arex_historique (dossier_id, at desc);
alter table public.arex_historique enable row level security;
create policy "arex lit historique" on public.arex_historique for select to authenticated using (public.arex_is_approved());
create policy "arex ecrit historique" on public.arex_historique for insert to authenticated with check (public.arex_is_editor() and user_id = auth.uid());

create table if not exists public.arex_vols (
  id uuid primary key default gen_random_uuid(), date date not null, vol text not null, heure text, trajet text,
  compagnie text, notes text, created_at timestamptz not null default now()
);
create index if not exists arex_vols_date_idx on public.arex_vols (date);
alter table public.arex_vols enable row level security;
create policy "arex lit vols" on public.arex_vols for select to authenticated using (public.arex_is_approved());
create policy "arex cree vols" on public.arex_vols for insert to authenticated with check (public.arex_is_editor());
create policy "arex modifie vols" on public.arex_vols for update to authenticated using (public.arex_is_editor()) with check (public.arex_is_editor());
create policy "arex supprime vols" on public.arex_vols for delete to authenticated using (public.arex_is_editor());

create table if not exists public.arex_modeles (
  id uuid primary key default gen_random_uuid(), nom text not null, info text, base text not null default 'autre',
  data jsonb not null default '{}'::jsonb, created_by uuid default auth.uid(), created_at timestamptz not null default now()
);
alter table public.arex_modeles enable row level security;
create policy "arex lit modeles" on public.arex_modeles for select to authenticated using (public.arex_is_approved());
create policy "arex cree modeles" on public.arex_modeles for insert to authenticated with check (public.arex_is_editor());
create policy "arex modifie modeles" on public.arex_modeles for update to authenticated using (public.arex_is_editor()) with check (public.arex_is_editor());
create policy "arex supprime modeles" on public.arex_modeles for delete to authenticated using (public.arex_is_editor());

create table if not exists public.arex_sauvegardes (
  id bigint generated always as identity primary key, created_at timestamptz not null default now(), origine text not null default 'auto',
  nb_dossiers int not null default 0, nb_vols int not null default 0,
  dossiers jsonb not null default '[]'::jsonb, vols jsonb not null default '[]'::jsonb, profils jsonb not null default '[]'::jsonb
);
alter table public.arex_sauvegardes enable row level security;
create policy "arex admin lit sauvegardes" on public.arex_sauvegardes for select to authenticated using (public.arex_is_admin());

create or replace function public.arex_faire_sauvegarde(p_origine text default 'auto') returns bigint language plpgsql security definer set search_path = public as $$
declare nid bigint;
begin
  if p_origine <> 'auto' and not public.arex_is_admin() then raise exception 'Réservé aux administrateurs'; end if;
  insert into public.arex_sauvegardes (origine, nb_dossiers, nb_vols, dossiers, vols, profils)
  select p_origine, (select count(*) from public.arex_dossiers), (select count(*) from public.arex_vols),
    coalesce((select jsonb_agg(to_jsonb(d)) from public.arex_dossiers d), '[]'::jsonb),
    coalesce((select jsonb_agg(to_jsonb(v)) from public.arex_vols v), '[]'::jsonb),
    coalesce((select jsonb_agg(jsonb_build_object('email',p.email,'nom',p.nom,'poste',p.poste,'role',p.role,'approved',p.approved)) from public.arex_profiles p), '[]'::jsonb)
  returning id into nid;
  delete from public.arex_sauvegardes where id not in (select id from public.arex_sauvegardes order by created_at desc limit 26);
  return nid;
end $$;
create or replace function public.arex_restaurer_dossier(p_sauvegarde bigint, p_dossier uuid) returns void language plpgsql security definer set search_path = public as $$
declare d jsonb;
begin
  if not public.arex_is_admin() then raise exception 'Réservé aux administrateurs'; end if;
  select x into d from public.arex_sauvegardes s, jsonb_array_elements(s.dossiers) x where s.id = p_sauvegarde and (x ->> 'id')::uuid = p_dossier;
  if d is null then raise exception 'Dossier introuvable dans cette sauvegarde'; end if;
  insert into public.arex_dossiers (id, data, statut, created_by, created_at, updated_at)
  values ((d->>'id')::uuid, d->'data', coalesce(d->>'statut','cours'), (d->>'created_by')::uuid, coalesce((d->>'created_at')::timestamptz, now()), now())
  on conflict (id) do update set data = excluded.data, statut = excluded.statut, updated_at = now();
  insert into public.arex_historique (dossier_id, dossier, action, details, user_id, user_email)
  values ((d->>'id')::uuid, d->'data'->>'dossier', 'restauration', jsonb_build_object('sauvegarde', p_sauvegarde), auth.uid(), lower(auth.jwt() ->> 'email'));
end $$;

do $$ declare f text; begin
  foreach f in array array['arex_is_approved()','arex_is_admin()','arex_is_editor()','arex_rejoindre()','arex_maj_mon_profil(text)','arex_vu()','arex_faire_sauvegarde(text)','arex_restaurer_dossier(bigint, uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ declare t text; begin
  foreach t in array array['arex_dossiers','arex_vols','arex_modeles','arex_profiles'] loop
    begin execute format('alter publication supabase_realtime add table public.%I', t); exception when duplicate_object then null; end;
  end loop;
end $$;

-- Sauvegarde automatique chaque dimanche à 23h, heure de la Réunion (19h UTC)
create extension if not exists pg_cron;
select cron.unschedule('arex-sauvegarde-hebdo') where exists (select 1 from cron.job where jobname = 'arex-sauvegarde-hebdo');
select cron.schedule('arex-sauvegarde-hebdo', '0 19 * * 0', $$select public.arex_faire_sauvegarde('auto')$$);

-- Infos à ne pas mettre dans le code public (contacts, bon de sûreté). Le contenu se saisit directement dans la base.
create table if not exists public.arex_prive (cle text primary key, valeur jsonb not null default '{}'::jsonb, updated_at timestamptz not null default now());
alter table public.arex_prive enable row level security;
revoke all on public.arex_prive from anon;
grant select, insert, update, delete on public.arex_prive to authenticated;
create policy "arex lit prive" on public.arex_prive for select to authenticated using (public.arex_is_approved());
create policy "arex admin ecrit prive" on public.arex_prive for all to authenticated using (public.arex_is_admin()) with check (public.arex_is_admin());
