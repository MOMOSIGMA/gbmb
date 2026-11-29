-- =====================================================================
-- REMISE À ZÉRO DE LA CAISSE (29/11/2026)  —  à lancer UNE SEULE FOIS
-- Supabase > SQL Editor > coller tout > Run.
--
-- Ce que fait le script :
--   1. Copie TOUS les mouvements actuels dans une table d'archive
--      (gbmb_mouvements_archive_20261129). Rien n'est perdu.
--   2. Garde l'achat de la moto et les versements du chauffeur
--      (pour que « remboursée à x % » reste juste).
--   3. Supprime tout le reste : dépenses de démarrage, prêts et
--      remboursements des associés. Chaque suppression est aussi
--      enregistrée dans l'historique (onglet Historique de l'appli).
--   4. Ajoute UNE ligne « Dépenses et remboursements de démarrage »
--      calculée pour que la caisse = 71 850 F (solde réel du compte).
--
-- Résultat : caisse 71 850 F, rapporté par la moto 71 850 F,
--            compte associés à 0 (plus personne ne doit rien).
-- Si quelque chose ne va pas, le script s'arrête et ne change RIEN.
-- =====================================================================

begin;

-- 0) Sécurité : on vérifie que les données sont bien celles qu'on a analysées
do $$
declare v numeric; n int;
begin
  select coalesce(sum(montant),0) into v from public.gbmb_mouvements
   where categorie = 'Versement chauffeur' and sens = 'in' and avance_par is null;
  if v <> 228000 then
    raise exception 'Versements chauffeur = % au lieu de 228000 : de nouveaux mouvements ont été ajoutés, demande-moi de mettre le script à jour.', v;
  end if;
  select count(distinct moto_id) into n from public.gbmb_mouvements
   where categorie = 'Versement chauffeur' and moto_id is not null;
  if n > 1 then raise exception 'Plusieurs motos trouvées : script prévu pour une seule moto.'; end if;
  if to_regclass('public.gbmb_mouvements_archive_20261129') is not null then
    raise exception 'La remise à zéro a déjà été faite (l''archive existe).';
  end if;
end $$;

-- 1) Archive complète (lisible seulement par les membres, comme le reste)
create table public.gbmb_mouvements_archive_20261129 as
  select * from public.gbmb_mouvements;
alter table public.gbmb_mouvements_archive_20261129 enable row level security;
create policy lire on public.gbmb_mouvements_archive_20261129
  for select to authenticated using (public.gbmb_est_membre());

-- 2) + 3) On supprime tout sauf l'achat de la moto et les versements
delete from public.gbmb_mouvements
 where categorie not in ('Versement chauffeur', 'Achat moto');

-- 4) La ligne de départ : versements − 71 850 = tout ce qui a été dépensé/remboursé
insert into public.gbmb_mouvements (sens, montant, date, categorie, projet, moto_id, note, avance_par)
select 'out',
       sum(montant) - 71850,
       date '2026-11-29',
       'Autre dépense',
       max(projet),
       (array_agg(moto_id) filter (where moto_id is not null))[1],
       'REMISE À ZÉRO : toutes les dépenses de démarrage (casque, carte grise, papiers, assurance, embrayage, garde…) et les remboursements aux associés de sept. à nov. 2026, regroupés. Détail : table gbmb_mouvements_archive_20261129. Solde réel du compte au 29/11/2026 : 71 850 F.',
       null
  from public.gbmb_mouvements
 where categorie = 'Versement chauffeur' and sens = 'in' and avance_par is null;

-- 5) Vérification : doit afficher caisse = 71850 et compte associés = 0
select
  sum(case when categorie <> 'Achat moto' and avance_par is null
           then case when sens = 'in' then montant else -montant end else 0 end) as caisse,
  coalesce(sum(case when avance_par is not null then 1 else 0 end),0)           as lignes_associes
from public.gbmb_mouvements;

commit;
