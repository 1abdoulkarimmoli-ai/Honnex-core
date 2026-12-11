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
| Suite 2 (rôles, établissements, invitations par poste) | **255 / 255 en un seul bloc** après correction de LOC-7 (1re exécution : 254 / 255) |
| Suite 3 (entreprise, vérification, propriété, archivage, audit enrichi) | **228 / 228 en un seul bloc** après correction du harnais (1re exécution : 198 / 228, échecs dus à un e-mail de test abîmé) |
| Anciens scripts (non conservés) | 07 : 45/45 · 08 : 114/115 · 09 : 74/75 · 10 : 106/110 + 17/17 · 11 : 113/115 · 11b : 43/43 · 12 : 124/124 · 13 : 65/67 puis 9/9 (échecs = erreurs de test, sauf un défaut réel corrigé par 11b) |
| Typecheck, lint, tests Vitest, build sur le code final (archive du 5 déc. 2026, `react-router-dom` 7.18.7) | **réussis sur le téléphone du propriétaire** (Termux, Node 26, Vite 5.4.21, Vitest 2.1.9) : `tsc --noEmit` sans erreur, `eslint --max-warnings 0` sans avertissement, 9 tests sur 9, build de 100 modules, message « TOUT PASSE ». Build Vercel également réussi |

## 3. Défaut de sécurité trouvé et corrigé pendant la phase
Migration 11b : `is_founder` et `can_view_all` renvoyaient NULL pour un non-membre, ce qui neutralisait des contrôles `if not (...)`. Corrigé par `coalesce(..., false)` et test de non-appartenance systématique. Aucune donnée réelle n'a été exposée (organisations de test uniquement).

## 4. Éléments bloquants ou non vérifiés (critères de la spécification non atteints)
1. *(fermé)* **CI GitHub** : exécution « CI / checks » **réussie en 48 s** sur `main` (checkout, Node 22, `npm ci`, `typecheck`, `lint`, `test`, `build`), puis **échec volontaire démontré** : une erreur de type ajoutée sur la branche jetable `ci-echec-test` a rendu l'exécution « CI #2 » **rouge** (49 s) alors que `main` reste verte (captures du propriétaire, 7-8 déc. 2026). L'étape exacte en échec n'était pas visible sur la capture (seule la ligne rouge l'est) ; l'erreur ajoutée était une erreur de typage.
2. *(fermé)* Les trois suites SQL ont chacune été rejouées en un seul bloc sans échec : 288 + 255 + 228 = 771 vérifications.
3. **Rejeu des migrations sur une base vierge** : **non fait**. Supabase refuse la création d'une branche de test sur l'offre actuelle (« Branching is supported only on the Pro plan or above », 8 déc. 2026 ; rien n'a été facturé). **Vérification de remplacement réalisée** : le texte des 15 fichiers de `supabase/migrations/` a été comparé (sans commentaires ni espaces) à celui réellement appliqué à la base : 12 identiques, **3 différents** (prototype historique, migration 11, migration 11b), **réécrits à partir du texte appliqué : 15 sur 15 identiques**. Cela prouve que le dépôt contient bien ce qui est en base, pas qu'un rejeu complet réussit (à faire avec Docker : `supabase db reset`).
4. **« Connexion récente »** : vérifiée avec une vraie session Supabase pour l'**archivage** (5-6 déc. 2026, capture du propriétaire) : refus « connexion récente exigée » au premier essai, ressaisie du mot de passe acceptée, archivage ensuite réussi et persistant après déconnexion / reconnexion. La **restauration** a aussi été vérifiée en conditions réelles (organisation de test archivée puis restaurée, « comme prévu », 6 déc. 2026). **Non vérifiée avec une vraie session** : la conclusion d'un transfert de propriété (la proposition l'a été).
5. **Interface incomplète** par rapport à la base : pas d'écran pour les droits individuels, les rôles personnalisés, les préférences utilisateur, le prénom/nom/nom d'utilisateur du profil, l'ajout de permissions à une invitation, ni l'envoi d'un justificatif de vérification (bucket privé non créé). Aucun administrateur de plateforme n'est défini : une entreprise ne peut pas encore passer « vérifiée ».
6. **Réglages Supabase** : Site URL et Redirect URLs réglés par le propriétaire (non vérifiable par mes outils ; à confirmer par un test d'e-mail de confirmation ou de réinitialisation). La protection contre les mots de passe compromis n'est **pas disponible** dans l'offre actuelle : risque accepté, noté dans le registre (entrée 23).
7. **Application publique** : pas de politique de contenu (CSP), pas de déploiement automatique (projet non relié à GitHub), pas de test navigateur des écrans de la tranche 2.
8. Le dépôt contient encore le prototype commerce historique (8 tables vides, ADR-0003) et l'ancien `security_suite.sql` obsolète.

## 5. Risques ouverts
- Dépendances : `npm audit --omit=dev` (code livré) = **0 vulnérabilité** après passage à `react-router-dom` 7.18.7 (5 déc. 2026) ; ~14 alertes restent sur des outils de développement non livrés, non analysées en détail. Version 7 construite, publiée (Vercel) et confirmée dans le navigateur par le propriétaire (parcours connexion, organisation, onglets, invitation : « ça passe »).
Voir `docs/SECURITY_RISKS.md` (21 entrées). Les plus importants : points 4, 6 et 7 ci-dessus, journalisation des refus par exception impossible (annulation de la transaction), droits historiques ADMIN toujours actifs en parallèle des postes.

## 6. Prochaine étape recommandée (une seule)
Exécuter `bash supabase/tests/run_tests.sh` sur une base de développement pour obtenir un passage complet des trois suites, puis relancer `npm run typecheck && npm run lint && npm test && npm run build` sur le téléphone et montrer l'onglet Actions de GitHub.
