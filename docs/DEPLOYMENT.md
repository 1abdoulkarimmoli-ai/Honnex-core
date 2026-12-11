# Déploiement
## État actuel
- Application publiée sur Vercel (projet `homnex-core`, équipe `projet-homnex`) : https://homnex-core.vercel.app
- Variables : `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` (clé publique « publishable »), jamais `service_role`.
- Le projet n'est pas relié à GitHub : chaque publication se fait par envoi des fichiers (outil Vercel) ; pour un déploiement automatique, relier le dépôt dans Vercel.
## Réglages Supabase requis (tableau de bord)
- Authentication → URL Configuration : Site URL `https://homnex-core.vercel.app` ; Redirect URLs `https://homnex-core.vercel.app/**`.
- Confirmation d'e-mail activée ; protection contre les mots de passe compromis à activer si l'offre le permet.
## Procédure
1. `npm run typecheck && npm run lint && npm test && npm run build` en local.
2. Publier (Vercel) ; vérifier le statut READY et ouvrir l'adresse.
3. Aucune migration distante sans validation : voir `docs/MIGRATIONS.md`.

## Dépôt GitHub
Dépôt privé du propriétaire (compte `1abdoulkarimmoli-ai`, nom actuel `Honnex-core`, faute de frappe à la création, renommage possible : mettre alors à jour l'adresse distante). Envoi depuis Termux par **clé de déploiement SSH** limitée à ce dépôt (aucun jeton à saisir). La CI se déclenche à chaque envoi et à chaque demande de fusion.
