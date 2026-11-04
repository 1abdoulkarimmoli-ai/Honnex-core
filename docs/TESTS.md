# Guide des tests
## Base de données (exécutés)
Script : `supabase/tests/security_suite.sql` (`psql "$DATABASE_URL" -f supabase/tests/security_suite.sql` ; le script ouvre `begin;` et finit par `rollback;` ; l'erreur `RESULT total=… fail=…` est voulue).
Suite de 125 vérifications exécutées sur le projet HOMNEX avec les vrais rôles `anon` / `authenticated` (SET ROLE + claims JWT), des utilisateurs de test créés dans `auth.users` et **annulés par rollback** (vérifié : 0 utilisateur / organisation après exécution). Résultat : 125 réussis, 0 échec.
Couverture : authentification (anon, session absente, banni, supprimé), organisations A et B, invitations (accepter, refuser, révoquer, expirée, réutilisée, mauvais compte), rôles OWNER/ADMIN/MEMBER, auto-promotion, isolation A↔B (lecture, modification, suppression, invitation), audit append-only, absence de jeton en clair, dernier OWNER.
Témoin négatif : une politique `using (true)` injectée volontairement fait passer la lecture inter-organisations de 0 à 1 ligne (le test détecte donc bien une faille).
## Front-end
`npm test` (Vitest) : validation et messages d'erreur. **Non exécuté à ce jour** (pas d'accès réseau dans l'environnement de rédaction).
