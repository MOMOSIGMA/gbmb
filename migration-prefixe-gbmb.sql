-- =========================================================
-- MIGRATION GBMB : ajouter le préfixe « gbmb_ » aux tables déjà créées.
-- Base partagée avec victorpronos. À lancer UNE SEULE FOIS dans Supabase > SQL Editor.
--
-- SANS RISQUE : vérifié le 2026-09-28, les tables profiles / motos / mouvements /
-- config / historique appartiennent bien à GBMB. victorpronos n'utilise aucun
-- de ces noms. Le renommage conserve toutes tes données (Momo, Gloria, réglages, motos).
-- =========================================================

-- ---------- 1) Renommer les tables (les données sont conservées) ----------
alter table public.profiles   rename to gbmb_profiles;
alter table public.motos      rename to gbmb_motos;
alter table public.mouvements rename to gbmb_mouvements;
alter table public.config     rename to gbmb_config;
alter table public.historique rename to gbmb_historique;

-- ---------- 1bis) Nouvelle table des fichiers (photos / papiers / justificatifs) ----------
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

-- ---------- 2) Fonctions préfixées ----------
create or replace function public.gbmb_est_membre() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.gbmb_profiles where id = auth.uid());
$$;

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

-- ---------- 3) Re-brancher les déclencheurs sur les fonctions préfixées ----------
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

-- ---------- 4) Sécurité : refaire les règles en pointant sur gbmb_est_membre() ----------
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
drop policy if exists lire on public.gbmb_historique;
create policy lire on public.gbmb_historique for select to authenticated using (public.gbmb_est_membre());

revoke all on public.gbmb_profiles, public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_historique, public.gbmb_fichiers from anon;
grant select on public.gbmb_profiles, public.gbmb_historique to authenticated;
grant select, insert, update, delete on public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_fichiers to authenticated;

-- ---------- 5) Realtime ----------
do $$ begin
  alter publication supabase_realtime add table public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_historique, public.gbmb_fichiers;
exception when duplicate_object then null; end $$;

-- ---------- 5bis) Stockage des images (bucket privé « gbmb_images ») ----------
insert into storage.buckets (id, name, public)
values ('gbmb_images', 'gbmb_images', false)
on conflict (id) do nothing;

drop policy if exists gbmb_images_lire      on storage.objects;
drop policy if exists gbmb_images_ajouter   on storage.objects;
drop policy if exists gbmb_images_modifier  on storage.objects;
drop policy if exists gbmb_images_supprimer on storage.objects;
create policy gbmb_images_lire      on storage.objects for select to authenticated using (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
create policy gbmb_images_ajouter   on storage.objects for insert to authenticated with check (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
create policy gbmb_images_modifier  on storage.objects for update to authenticated using (bucket_id = 'gbmb_images' and public.gbmb_est_membre()) with check (bucket_id = 'gbmb_images' and public.gbmb_est_membre());
create policy gbmb_images_supprimer on storage.objects for delete to authenticated using (bucket_id = 'gbmb_images' and public.gbmb_est_membre());

-- ---------- 6) Ménage : supprimer les anciennes fonctions sans préfixe ----------
-- (plus aucune règle ni déclencheur ne les utilise après les étapes ci-dessus)
drop function if exists public.est_membre();
drop function if exists public.tg_auteur();
drop function if exists public.tg_historique();

-- Anciens index redondants laissés par le renommage (facultatif)
drop index if exists public.mouvements_date_idx;
drop index if exists public.historique_fait_le_idx;
create index if not exists gbmb_mouvements_date_idx on public.gbmb_mouvements(date);
create index if not exists gbmb_historique_fait_le_idx on public.gbmb_historique(fait_le desc);
