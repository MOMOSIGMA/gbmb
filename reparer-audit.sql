-- =========================================================
-- RÉPARATION de l'audit (traces d'ajout / modification / SUPPRESSION)
-- À lancer dans Supabase > SQL Editor. Sans risque, ne renomme rien,
-- ne supprime aucune donnée. Repose les fonctions, déclencheurs,
-- règles de sécurité (dont la suppression) et les droits.
-- Nécessite que les tables gbmb_* existent déjà (migration faite).
-- =========================================================

-- 1) Fonctions
create or replace function public.gbmb_est_membre() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.gbmb_profiles where id = auth.uid());
$$;

create or replace function public.gbmb_tg_auteur() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.created_at := now(); new.created_by := auth.uid();
  else
    new.created_at := old.created_at; new.created_by := old.created_by;
  end if;
  new.updated_at := now(); new.updated_by := auth.uid();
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

-- 2) Déclencheurs (auteur + historique) sur chaque table suivie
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

-- 3) Règles de sécurité, dont la SUPPRESSION (souvent la cause du problème)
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

-- 4) Droits
grant select on public.gbmb_profiles, public.gbmb_historique to authenticated;
grant select, insert, update, delete on public.gbmb_motos, public.gbmb_mouvements, public.gbmb_config, public.gbmb_fichiers to authenticated;

-- 5) Vérification : liste les tables qui ont bien le déclencheur d'historique
select tgrelid::regclass as table_suivie
from pg_trigger
where tgname = 'historique' and not tgisinternal
order by 1;
