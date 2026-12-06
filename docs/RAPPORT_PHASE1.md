# HOMNEX CORE — Rapport final de la Phase 1

Date du rapport : 2 décembre 2026. Statut global : **PHASE 1 NON DÉCLARÉE TERMINÉE** (voir « Éléments bloquants »).

## 1. Ce qui est en place et vérifié
- **Base de données** (projet Supabase HOMNEX) : 13 migrations du noyau appliquées (fichiers dans `supabase/migrations/`), 27 tables toutes sous RLS, 41 fonctions SECURITY DEFINER toutes avec `search_path` fixé, aucune fonction publique exécutable par `anon`.
- **Identité** : inscription, connexion, déconnexion, mot de passe oublié, routes privées, profil. Vérifié dans le navigateur (téléphone, puis adresse publique).
- **Organisations, membres, invitations** : création, plusieurs organisations par utilisateur, invitation par lien à jeton haché (SHA-256), aperçu avant acceptation, expiration, révocation, limitation des essais. Vérifié en base (suites 1 et 2) et dans l'interface par le propriétaire du projet.
- **Rôles et permissions** : propriétaire unique, 13 postes modèles, 40 permissions, droits individuels, établissements, droits limités à un établissement, directeur en lecture seule, transfert de propriété en 3 temps, archivage restaurable 30 jours.
- **Isolation entre organisations** : 24 opérations × 3 profils (non-membre, sans organisation, fondateur d'une autre entreprise) refusées avec `access_denied`, lectures directes vides, écritures directes refusées.
- **Audit** : journal en ajout seul (UPDATE, DELETE, TRUNCATE refusés même pour le propriétaire de la base), anciennes et nouvelles valeurs, aucune donnée sensible vérifiée (jetons, e-mails, notes, numéros).
- **Application publique** : https://homnex-core.vercel.app (projet Vercel `homnex-core`). La construction (`tsc` puis `vite build`) a réussi.

## 2. Résultats de tests réellement observés
| Élément | Résultat |
|---|---|
| Suite 1 (confidentialité, isolation, escalade, invitations, audit) | 288 / 288 |
| Suite 2 (rôles, établissements, invitations par poste) | 254 / 255 ; l'échec était une erreur de test, corrigée et revérifiée seule (5 / 5) |
| Suite 3 (entreprise, vérification, propriété, archivage, audit enrichi) | 198 / 228 ; les 30 échecs venaient d'une erreur du harnais (e-mail de test abîmé), sections concernées rejouées après correction : 65 / 65 |
| Anciens scripts (non conservés) | 07 : 45/45 · 08 : 114/115 · 09 : 74/75 · 10 : 106/110 + 17/17 · 11 : 113/115 · 11b : 43/43 · 12 : 124/124 · 13 : 65/67 puis 9/9 (échecs = erreurs de test, sauf un défaut réel corrigé par 11b) |
| Typecheck, lint, tests Vitest, build sur le code final (archive du 4 déc. 2026) | **réussis sur le téléphone du propriétaire** (Termux, Node 26, Vite 5.4.21, Vitest 2.1.9) : `tsc --noEmit` sans erreur, `eslint --max-warnings 0` sans avertissement, 9 tests sur 9, build de 100 modules, message « TOUT PASSE ». Build Vercel également réussi |

## 3. Défaut de sécurité trouvé et corrigé pendant la phase
Migration 11b : `is_founder` et `can_view_all` renvoyaient NULL pour un non-membre, ce qui neutralisait des contrôles `if not (...)`. Corrigé par `coalesce(..., false)` et test de non-appartenance systématique. Aucune donnée réelle n'a été exposée (organisations de test uniquement).

## 4. Éléments bloquants ou non vérifiés (critères de la spécification non atteints)
1. **CI GitHub jamais vérifiée** : aucun résultat de l'onglet Actions n'a été vu. Le dépôt GitHub n'a jamais été lisible depuis cet environnement.
2. Les suites 2 et 3 n'ont pas été relancées d'un seul bloc après correction de leurs erreurs de test (corrections revérifiées par morceaux).
3. **Rejeu des migrations sur une base vierge** jamais fait (impossible sur le téléphone, pas de Docker).
4. **« Connexion récente »** (transfert, archivage, restauration) vérifiée avec des jetons simulés uniquement ; la ressaisie du mot de passe avec de vrais jetons Supabase n'a pas été testée.
5. **Interface incomplète** par rapport à la base : pas d'écran pour les droits individuels, les rôles personnalisés, les préférences utilisateur, le prénom/nom/nom d'utilisateur du profil, l'ajout de permissions à une invitation, ni l'envoi d'un justificatif de vérification (bucket privé non créé). Aucun administrateur de plateforme n'est défini : une entreprise ne peut pas encore passer « vérifiée ».
6. **Réglages à faire dans le tableau de bord Supabase** : URL de redirection (Site URL + Redirect URLs de l'adresse publique) et protection contre les mots de passe compromis (désactivée).
7. **Application publique** : pas de politique de contenu (CSP), pas de déploiement automatique (projet non relié à GitHub), pas de test navigateur des écrans de la tranche 2.
8. Le dépôt contient encore le prototype commerce historique (8 tables vides, ADR-0003) et l'ancien `security_suite.sql` obsolète.

## 5. Risques ouverts
- `npm install` signale **16 vulnérabilités** (11 modérées, 2 élevées, 3 critiques) dans les dépendances. Leur nature (outils de développement ou code livré aux utilisateurs) n'a pas encore été examinée : à vérifier avec `npm audit --omit=dev`.
Voir `docs/SECURITY_RISKS.md` (21 entrées). Les plus importants : points 4, 6 et 7 ci-dessus, journalisation des refus par exception impossible (annulation de la transaction), droits historiques ADMIN toujours actifs en parallèle des postes.

## 6. Prochaine étape recommandée (une seule)
Exécuter `bash supabase/tests/run_tests.sh` sur une base de développement pour obtenir un passage complet des trois suites, puis relancer `npm run typecheck && npm run lint && npm test && npm run build` sur le téléphone et montrer l'onglet Actions de GitHub.
