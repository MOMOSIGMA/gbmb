# gbmb

**Notre flotte** — petite application web pour suivre une flotte de motos (location / cession à des chauffeurs), les mouvements d'argent, les objectifs et l'historique. Site statique (HTML + JS) branché sur Supabase.

## Fichiers
- `index (1).html` — l'application.
- `config.js` — l'URL et la clé publique Supabase à renseigner.
- `schema.sql` — la base de données (nouvelle installation).
- `migration-prefixe-gbmb.sql` — à lancer si l'ancienne version (tables sans préfixe) avait déjà été créée.
- `LISEZMOI.md` — guide d'installation détaillé.

## Notes importantes
- La base Supabase est **partagée avec le projet victorpronos**. Toutes les tables, fonctions et le bucket d'images de la flotte sont préfixés `gbmb_` pour éviter tout conflit.
- Les images (photos de moto, papiers, justificatifs) sont stockées dans le bucket privé **`gbmb_images`**, accessible aux seuls membres.
- Ne jamais committer le fichier `.env` ni la clé `service_role`. La clé **anon** dans `config.js` peut être publique : la base est protégée par les règles (RLS).
