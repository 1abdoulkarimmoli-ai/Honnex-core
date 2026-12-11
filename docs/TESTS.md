# Guide des tests
## Base de données (exécutés)
Script : `supabase/tests/security_suite.sql` (`psql "$DATABASE_URL" -f supabase/tests/security_suite.sql` ; le script ouvre `begin;` et finit par `rollback;` ; l'erreur `RESULT total=… fail=…` est voulue).
Suite de 125 vérifications exécutées sur le projet HOMNEX avec les vrais rôles `anon` / `authenticated` (SET ROLE + claims JWT), des utilisateurs de test créés dans `auth.users` et **annulés par rollback** (vérifié : 0 utilisateur / organisation après exécution). Résultat : 125 réussis, 0 échec.
Couverture : authentification (anon, session absente, banni, supprimé), organisations A et B, invitations (accepter, refuser, révoquer, expirée, réutilisée, mauvais compte), rôles OWNER/ADMIN/MEMBER, auto-promotion, isolation A↔B (lecture, modification, suppression, invitation), audit append-only, absence de jeton en clair, dernier OWNER.
Témoin négatif : une politique `using (true)` injectée volontairement fait passer la lecture inter-organisations de 0 à 1 ligne (le test détecte donc bien une faille).
## Front-end
`npm test` (Vitest) : validation et messages d'erreur. **Non exécuté à ce jour** (pas d'accès réseau dans l'environnement de rédaction).

## Lot 1.2 (exécutés, scripts non encore enregistrés dans le dépôt)
- Migration 07 (catalogue et rôles modèles) : 45 vérifications, 0 échec.
- Migration 08 (postes, droits individuels, has_permission) : 115 vérifications ; 114 réussies. L'échec restant (AUD-02) est une erreur de comptage dans le test (3 événements de droits sont journalisés, pas 4) ; le test corrigé n'a pas été relancé.
- Couverture : scénarios fondateur, directeur, livreur, caissier, escalade de privilèges, isolation entre entreprises, accès après retrait, absence de données sensibles dans l'audit.
- À faire : enregistrer ces scripts dans `supabase/tests/` et les rejouer sur une base locale.
- Migration 09 (établissements et postes limités à un établissement) : 75 vérifications ; 74 réussies. L'échec restant (SC-16) vient de l'ordre de mon script (l'établissement de l'autre organisation était créé après le test) ; le même contrôle, placé après sa création (SC-18), réussit. Test corrigé non relancé.
- Migration 10 (invitations par poste/établissement/permissions, aperçu, historique, limitation des essais) : 110 vérifications dont 106 réussies ; les 4 échecs venaient de l'ordre de mon script (une invitation « Employé » déjà en attente bloquait, à raison, la seconde pour la même adresse). Ce scénario a été rejoué correctement : 17 vérifications sur 17 réussies (révocation puis nouvelle invitation, directeur invité, droits limités). Scripts non encore enregistrés dans le dépôt.
- Migration 11 (profils, préférences, profil d'entreprise, vérification) : 115 vérifications ; 113 réussies. Un échec était une vraie faille (voir ci-dessous), l'autre une attente erronée de mon test (la plateforme peut valider directement un dossier « en attente »).
- **Faille trouvée et corrigée (migration 11b)** : `is_founder` et `can_view_all` renvoyaient NULL pour un non-membre ; un contrôle de la forme `if not (… or …)` ne se déclenchait alors pas, et un utilisateur d'une autre entreprise pouvait lire le statut de vérification d'une organisation (aucune vérification n'existait encore en base : aucune donnée réelle exposée). Correctif testé : 43 vérifications sur 43, dont un contrôle d'accès refusé pour un non-membre sur 17 fonctions publiques et un contrôle « jamais NULL » sur 6 fonctions d'autorisation.
- Règle à retenir : toute fonction d'autorisation doit renvoyer true/false (jamais NULL) ; tester systématiquement avec un non-membre.
- Migration 12 (propriété unique, transfert en 3 temps, archivage, restauration) : 124 vérifications sur 124 réussies (aucun échec). L'authentification récente est testée avec un jeton simulé contenant `amr` (connexion récente / ancienne / absente) ; **le comportement avec de vrais jetons Supabase n'a pas été vérifié** (à tester dans le navigateur : se reconnecter puis confirmer).
- **Suite historique (125 vérifications, fichier `supabase/tests/security_suite.sql`) : non rejouée depuis la migration 05.** Changement volontaire de règle : on ne promeut plus un second OWNER via `change_member_role` (erreur `use_ownership_transfer`) ; les tests OWN-04 à OWN-08 de ce fichier sont à adapter (le transfert officiel remplace la promotion).
- Migration 13 (audit étendu, événements de sécurité, lecture du journal par le directeur) : 67 vérifications dont 65 réussies ; les 2 échecs venaient de mon test (dans une même transaction tous les événements ont la même heure, donc « le plus récent » était arbitraire). Rejouées sans dépendre de l'ordre : 9 sur 9.
- Constat de fin de lot 1.2 sur la base : 27 tables toutes sous RLS, 41 fonctions SECURITY DEFINER toutes avec `search_path` fixé, aucune table sans RLS.
- **Limite connue** : seuls les échecs qui n'annulent pas la transaction sont consignés dans `security_events` (essais d'invitation invalides, blocage). Les refus qui lèvent une erreur (ex. accès refusé) annulent aussi leur propre journalisation ; les consigner exigerait de renvoyer l'erreur dans la réponse ou d'utiliser un journal externe (log drain).

## Interface (tranche 2 du lot 1.2)
- Construit avec succès chez Vercel (`tsc --noEmit` puis `vite build`, Node 22) : établissements, entreprise et vérification, journal, transfert de propriété, archivage et ressaisie du mot de passe.
- Non vérifié : `lint`, tests Vitest, comportement dans un navigateur, et ressaisie du mot de passe avec de vrais jetons (claim `amr`).

## Suites de tests de sécurité enregistrées dans le dépôt (`supabase/tests/`)
Lancement : `DATABASE_URL=<base de développement> bash supabase/tests/run_tests.sh` (chaque suite = une transaction annulée à la fin ; le message « RESULT total=N fail=M » est volontaire).
Le fichier historique `security_suite.sql` (125 vérifications) est **obsolète** depuis la migration 05 (règle du propriétaire unique) et n'a pas été rejoué ; les suites ci-dessous le remplacent.

| Suite | Contenu | Dernier résultat réellement observé (base HOMNEX, transaction annulée) |
|---|---|---|
| `01_core_isolation.sql` | privilèges des tables et fonctions, sessions (banni, supprimé, non confirmé), isolation A/B (24 appels × 3 profils), escalade, propriétaire unique, invitations classiques, audit en ajout seul | **288 / 288** |
| `02_rbac_locations_invitations.sql` | catalogue de 40 permissions et 13 postes, directeur / livreur / caissier, droits individuels, établissements et droits limités, invitations par poste, limitation des essais, événements de sécurité, retrait de membre | **255 / 255 en un seul bloc** (6 déc. 2026, après correction de LOC-7). Première exécution : 254 / 255 |
| `03_company_ownership_audit.sql` | profils et préférences, profil d'entreprise, vérification manuelle, audit enrichi, transfert de propriété, archivage et restauration | **228 / 228 en un seul bloc** (5 déc. 2026, après correction du harnais). Première exécution : 198 / 228, les 30 échecs venaient d'un e-mail de test abîmé par le remplacement `@E` |

Après les exécutions : aucun compte ni donnée de test ne reste en base (5 comptes, 6 organisations, aucun administrateur de plateforme, aucun événement de sécurité de test).

Limites : les trois suites ont été exécutées sur la base HOMNEX (production du projet) en transaction annulée, jamais sur une base vierge reconstruite à partir des migrations.

## Contrôles du code front (4 déc. 2026, téléphone du propriétaire)
`npm install && npm run typecheck && npm run lint && npm test && npm run build` : tout passe (tsc sans erreur, eslint sans avertissement, 9 tests Vitest sur 9, build Vite de 100 modules).

**Total observé en un seul bloc par suite : 288 + 255 + 228 = 771 vérifications, 0 échec** (base HOMNEX, transactions annulées, aucune donnée de test conservée : 5 comptes, 7 organisations dont celles créées par le propriétaire, aucun compte de test, aucun administrateur de plateforme).

## CI GitHub (7-8 déc. 2026)
- `main` : CI #1 verte (48 s). Branche jetable `ci-echec-test` avec une erreur de type volontaire : CI #2 **rouge** (49 s) : le contrôle échoue bien quand il détecte une erreur. La branche de test est à supprimer après usage.
