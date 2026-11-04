# Instructions pour Claude Code — HOMNEX CORE Phase 1
Statut : Phase 1 NON TERMINÉE tant que `bash scripts/verify-phase1.sh` n'affiche pas « tous les contrôles ont réussi ».
1. Lance `bash scripts/verify-phase1.sh` et lis `verify-phase1.log`.
2. Corrige chaque FAIL à la racine du problème (pas de contournement, pas de règle lint désactivée sans raison, pas de test supprimé), relance, répète.
3. Commite `package-lock.json`. Pousse sur une branche et vérifie la CI GitHub (ne fusionne pas sans accord).
4. Teste dans un navigateur (`npm run dev`, projet Supabase de développement) : inscription, confirmation, connexion, création d'organisation, invitation (lien copié, compte invité), acceptation, rôles, SettingsPage, déconnexion.
5. Règles : jamais de reset ni de migration sur le projet distant HOMNEX ; jamais de secret dans le dépôt ni de clé service_role côté navigateur ; rapporter uniquement des résultats réellement obtenus.
