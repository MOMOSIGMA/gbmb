-- Renomme les anciens mouvements « Compte associé » avec le nom actuel de la catégorie.
-- L'application les reconnaît déjà sous les deux noms ; ce script remet simplement les données au propre.
-- À lancer une fois dans Supabase > SQL Editor, APRÈS avoir lancé verifier-caisse.sql. Sans risque :
-- seul le nom de la catégorie change (la modification apparaîtra dans l'historique de l'application).
update public.gbmb_mouvements
set categorie = 'Prêt / remboursement (associé)'
where categorie = 'Compte associé';
