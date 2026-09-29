-- =========================================================
-- GBMB / Notre flotte : base de données partagée (Supabase / Postgres)
-- Base MUTUALISÉE avec un autre projet (victorpronos).
-- Toutes les tables, fonctions et déclencheurs sont préfixés « gbmb_ »
-- pour ne jamais entrer en collision avec l'autre projet.
-- À exécuter dans Supabase > SQL Editor.
-- =========================================================

-- Les deux personnes autorisées (liées aux comptes de connexion)
create table if not exists public.gbmb_profiles (
  id  uuid primary key references auth.users(id) on delete cascade,
  nom text not null
);

create table if not exists public.gbmb_motos (
  id              uuid primary key default gen_random_uuid(),
  nom             text not null,
  chauffeur       text,
  prix            numeric not null default 0,
  date_achat      date,
  tarif_jour      numeric not null default 0,
  attendu_mois    numeric not null default 0,
  type            text not null default 'location' check (type in ('location','cession')),
  montant_cession numeric not null default 0,
  statut          text not null default 'active' check (statut in ('active','panne','arretee','vendue')),
  notes           text,
  created_at timestamptz, created_by uuid,
  updated_at timestamptz, updated_by uuid
);

create table if not exists public.gbmb_mouvements (
  id        uuid primary key default gen_random_uuid(),
  sens      text not null check (sens in ('in','out')),
  montant   numeric not null check (montant > 0),
  date      date not null default current_date,
  categorie text not null,
  projet    text,
  moto_id   uuid references public.gbmb_motos(id) on delete set null,
  note      text,
  avance_par uuid,   -- associé qui a avancé/pris l'argent (null = caisse de la flotte)
  created_at timestamptz, created_by uuid,
  updated_at timestamptz, updated_by uuid
);
create index if not exists gbmb_mouvements_date_idx on public.gbmb_mouvements(date);

-- Fichiers (photos de moto, papiers de moto, justificatifs de mouvement)
-- Les fichiers eux-mêmes sont dans le bucket Storage « gbmb_images » ; ici on garde le lien.
create table if not exists public.gbmb_fichiers (
  id          uuid primary key default gen_random_uuid(),
  cible       text not null check (cible in ('moto','mouvement')),
  cible_id    uuid not null,
  categorie   text not null check (categorie in ('photo','papier','justificatif')),
  chemin      text not null,
  nom_fichier text,
  created_at timestamptz, created_by uuid,
  updated_at timestamptz, updated_by uuid
);
create index if not exists gbmb_fichiers_cible_idx on public.gbmb_fichiers(cible, cible_id);

-- Réglages communs (une seule ligne)
create table if not exists public.gbmb_config (
  id   int primary key default 1 check (id = 1),
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz, created_by uuid,
  updated_at timestamptz, updated_by uuid
);

-- Historique : chaque ajout, modification et suppression, avec son auteur.
-- Personne ne peut le modifier ni l'effacer depuis le site.
create table if not exists public.gbmb_historique (
  id         bigserial primary key,
  fait_le    timestamptz not null default now(),
  user_id    uuid,
  table_name text not null,
  action     text not null,
  row_id     text,
  ancien     jsonb,
  nouveau    jsonb
);
create index if not exists gbmb_historique_fait_le_idx on public.gbmb_historique(fait_le desc);

-- ---------- Fonctions ----------
create or replace function public.gbmb_est_membre() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.gbmb_profiles where id = auth.uid());
$$;

-- Qui a créé / qui a modifié : rempli par la base, impossible à falsifier depuis le site
create or replace function public.gbmb_tg_auteur() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.created_at := now();
    new.created_by := auth.uid();
  else
    new.created_at := old.created_at;
    new.created_by := old.created_by;
  end if;
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end $$;

create or replace function public.gbmb_tg_historique() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    insert into public.gbmb_historique(user_id, table_name, action, row_id, ancien, nouveau)
    values (auth.uid(), tg_table_name, 'delete', old.id::text, to_jsonb(old), null);
  elsif tg_op = 'UPDATE' then
    insert into public.gbmb_historique(user_id, table_name, action, row_id, ancien, nouveau)
    values (auth.uid(), tg_table_name, 'update', new.id::text, to_jsonb(old), to_jsonb(new));
  else
    insert into public.gbmb_historique(user_id, table_name, action, row_id, ancien, nouveau)
    values (auth.uid(), tg_table_name, 'insert', new.id::text, null, to_jsonb(new));
  end if;
  return null;
end $$;

-- ---------- Déclencheurs ----------
do $$
declare t text;
begin
  foreach t in array array['gbmb_motos','gbmb_mouvements','gbmb_config','gbmb_fichiers'] loop
    execute format('drop trigger if exists auteur on public.%I', t);
    execute format('create trigger auteur before insert or update on public.%I for each row execute function public.gbmb_tg_auteur()', t);
    execute format('drop trigger if exists historique on public.%I', t);
    execute format('create trigger historique after insert or update or delete on public.%I for each row execute function public.gbmb_tg_historique()', t);
  end loop;
end $$;

-- ---------- Sécurité : seuls les membres lisent et écrivent ----------
alter table public.gbmb_profiles   enable row level security;
alter table public.gbmb_motos      enable row level security;
alter table public.gbmb_mouvements enable row level security;
alter table public.gbmb_config     enable row level security;
alter table public.gbmb_historique enable row level security;
alter table public.gbmb_fichiers   enable row level security;

do $$
declare t text;
begin
  foreach t in array array['gbmb_motos','gbmb_mouvements','gbmb_config','gbmb_fichiers'] loop
    execute format('drop policy if exists lire on public.%I', t);
    execute format('drop policy if exists ajouter on public.%I', t);
    execute format('drop policy if exists modifier on public.%I', t);
    execute format('drop policy if exists supprimer on public.%I', t);
    execute format('create policy lire on public.%I for select to authenticated using (public.gbmb_est_membre())', t);
    execute format('create policy ajouter on public.%I for insert to authenticated with check (public.gbmb_est_membre())', t);
    execute format('create policy modifier on public.%I for update to authenticated using (public.gbmb_est_membre()) with check (public.gbmb_est_membre())', t);
    execute format('create policy supprimer on public.%I for delete to authenticated using (public.gbmb_est_membre())', t);
  end loop;
end $$;

drop policy if exists lire on public.gbmb_profiles;
create policy lire on public.gbmb_profiles for select to authenticated using (public.gbmb_est_membre());
-- Historique : lecture seule (aucune règle d'ajout, de modification ni de suppression)
drop policy if exists lire on public.gbmb_historique;
create policy lire on public.gbmb_historique for select to authenticated using (public.gbmb_est_membre());

revoke all on public.gbmb_profiles, public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_historique, public.gbmb_fichiers from anon;
grant select on public.gbmb_profiles, public.gbmb_historique to authenticated;
grant select, insert, update, delete on public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_fichiers to authenticated;

-- Réglages de départ
insert into public.gbmb_config(id, data)
values (1, '{"objectif":5000000,"prixMoto":550000,"tarifJour":4000,"joursMois":26,"valeurResiduelle":60,"projets":["Flotte motos","Autre"]}')
on conflict (id) do nothing;

-- Mise à jour en direct sur les deux téléphones
do $$ begin
  alter publication supabase_realtime add table public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_historique, public.gbmb_fichiers;
exception when duplicate_object then null; end $$;

-- ---------- Stockage des images (bucket privé « gbmb_images ») ----------
-- Un seul bucket pour la flotte, isolé de victorpronos par le préfixe et les règles ci-dessous.
insert into storage.buckets (id, name, public)
values ('gbmb_images', 'gbmb_images', false)
on conflict (id) do nothing;

-- Seuls les membres de la flotte peuvent voir / déposer / supprimer dans ce bucket.
drop policy if exists gbmb_images_lire      on storage.objects;
drop policy if exists gbmb_images_ajouter   on storage.objects;
drop policy if exists gbmb_images_modifier  on storage.objects;
drop policy if exists gbmb_images_supprimer on storage.objects;
create policy gbmb_images_lire      on storage.objects for select to authenticated using (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
create policy gbmb_images_ajouter   on storage.objects for insert to authenticated with check (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
create policy gbmb_images_modifier  on storage.objects for update to authenticated using (bucket_id = 'gbmb_images' and public.gbmb_est_membre()) with check (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
create policy gbmb_images_supprimer on storage.objects for delete to authenticated using (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
