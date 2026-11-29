-- Vérification des montants de la flotte. LECTURE SEULE : ne modifie rien.
-- À lancer dans Supabase > SQL Editor. Comparer « argent_en_caisse » avec le solde réel du compte.

-- 1. Les grands totaux, calculés comme la nouvelle version de l'application
select
  sum(case when (categorie in ('Prêt / remboursement (associé)','Compte associé') or avance_par is null)
            and categorie <> 'Achat moto'
           then case when sens = 'in' then montant else -montant end else 0 end)          as argent_en_caisse,
  sum(case when categorie not in ('Prêt / remboursement (associé)','Compte associé','Apport salaire')
            and sens = 'in' then montant else 0 end)
  - sum(case when categorie not in ('Prêt / remboursement (associé)','Compte associé','Achat moto')
            and sens = 'out' then montant else 0 end)                                      as rapporte_par_les_motos,
  sum(case when categorie not in ('Prêt / remboursement (associé)','Compte associé')
            and sens = 'in' then montant else 0 end)
  - sum(case when categorie not in ('Prêt / remboursement (associé)','Compte associé','Achat moto')
            and sens = 'out' then montant else 0 end)                                      as ancien_montant_affiche
from public.gbmb_mouvements;

-- 2. Le compte de chaque associé (> 0 : la flotte lui doit ; < 0 : il doit à la flotte)
select p.nom,
  sum(case when m.categorie in ('Prêt / remboursement (associé)','Compte associé')
           then case when m.sens = 'in' then m.montant else -m.montant end
           else case when m.sens = 'out' then m.montant else -m.montant end end) as solde
from public.gbmb_mouvements m
left join public.gbmb_profiles p on p.id = m.avance_par
where m.avance_par is not null
group by p.nom;

-- 3. Les totaux par catégorie, pour retrouver un écart à la main
select categorie, sens, (avance_par is not null) as paye_ou_garde_par_un_associe,
       count(*) as nombre, sum(montant) as total
from public.gbmb_mouvements
group by 1, 2, 3
order by 1, 2;
