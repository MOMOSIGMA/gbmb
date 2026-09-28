# Notre flotte : installation

Le site est composé de trois fichiers : `index.html`, `config.js` et `schema.sql` (la base de données). Compte environ 20 minutes.

## 1. Créer la base (Supabase, gratuit)

Cette base est **partagée avec le projet victorpronos**. Pour éviter tout conflit, toutes les tables de la flotte sont préfixées `gbmb_`.

- **Nouvelle installation** : ouvre **SQL Editor**, colle tout le contenu de `schema.sql` et clique sur **Run**.
- **Tu avais déjà lancé l'ancienne version** (tables sans préfixe) : lance à la place `migration-prefixe-gbmb.sql` une seule fois. Il renomme tes tables en `gbmb_` **en conservant toutes tes données** (comptes, réglages, motos).

## 2. Créer vos deux comptes

1. Dans **Authentication > Users**, clique sur **Add user > Create new user**.
2. Crée ton compte (ton e-mail + un mot de passe) en cochant **Auto Confirm User**.
3. Fais pareil pour le compte de Gloria.

## 3. Bloquer les inscriptions

Dans **Authentication > Sign In / Providers**, désactive **Allow new users to sign up**. Ainsi, personne d'autre ne peut créer de compte.

## 4. Déclarer les deux membres

Dans **SQL Editor**, lance ceci en remplaçant les deux e-mails :

```sql
insert into public.gbmb_profiles (id, nom)
select id, 'Momo' from auth.users where email = 'TON_EMAIL@exemple.com';

insert into public.gbmb_profiles (id, nom)
select id, 'Gloria' from auth.users where email = 'EMAIL_DE_GLORIA@exemple.com';
```

Seules les personnes présentes dans `gbmb_profiles` peuvent lire et écrire. Le nom affiché dans l'historique vient de là.

## 5. Brancher le site

Dans **Project Settings > API**, copie la **Project URL** et la clé publique (**anon** ou **publishable**, jamais la clé `service_role`). Colle-les dans `config.js`.

## 6. Mettre en ligne

Au choix, le plus simple :

- **Netlify** : va sur app.netlify.com/drop et glisse le dossier contenant les trois fichiers. Le site est en ligne en quelques secondes.
- **Vercel** ou **GitHub Pages** fonctionnent aussi : c'est un site statique, aucun serveur à gérer.

Sur le téléphone, ouvre le lien puis « Ajouter à l'écran d'accueil » pour l'avoir comme une appli.

## Ce que garantit la base

- Chaque ligne enregistre **qui l'a créée** et **qui l'a modifiée en dernier**, rempli par la base elle-même (impossible à falsifier depuis le site).
- Chaque ajout, modification et suppression est copié dans la table `historique` avec l'auteur, la date, l'ancienne et la nouvelle valeur. Le site ne peut que **lire** cet historique : ni toi ni Gloria ne pouvez l'effacer depuis l'appli.
- Seul le propriétaire du projet Supabase (toi, depuis le tableau de bord) a techniquement la main sur la base. Si vous voulez une confiance totale, vous pouvez aussi donner à Gloria un accès au tableau de bord Supabase.

## Sauvegarde

Le plan gratuit de Supabase met en pause un projet inactif pendant une semaine. En l'utilisant tous les jours, pas de souci. Pour une copie de sécurité, exporte de temps en temps les tables `mouvements` et `motos` en CSV depuis **Table Editor**.
