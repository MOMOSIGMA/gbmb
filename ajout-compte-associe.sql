-- Ajoute le suivi « compte associés » : qui a avancé / pris l'argent sur un mouvement.
-- À lancer une fois dans Supabase > SQL Editor. Sans risque.
alter table public.gbmb_mouvements add column if not exists avance_par uuid;
