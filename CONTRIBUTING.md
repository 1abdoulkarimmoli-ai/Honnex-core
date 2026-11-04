# Contribuer
- Branche par changement, pull request obligatoire, CI verte avant fusion.
- Toute modification de schéma = nouvelle migration versionnée, non destructive, testée (voir `docs/TESTS.md`).
- Jamais de secret dans le dépôt ; jamais de clé `service_role` côté navigateur.
- Toute nouvelle table privée porte `organization_id`, active la RLS et reçoit des privilèges explicites (aucun défaut).
- Toute fonction `SECURITY DEFINER` : `set search_path = ''`, objets qualifiés, `revoke ... from public, anon`, `grant` ciblé.
- Pas de dépendance sans raison technique documentée.
