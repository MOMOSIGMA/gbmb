-- Ajoute le champ « versement attendu par mois » sur les motos (rythme flexible).
-- À lancer une fois dans Supabase > SQL Editor. Sans risque.
alter table public.gbmb_motos add column if not exists attendu_mois numeric not null default 0;
