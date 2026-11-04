# ADR-0001 — Isolation multi-organisations par RLS + RPC
**Choix** : SELECT sous RLS ; toutes les écritures via RPC SECURITY DEFINER ; aucun INSERT/UPDATE/DELETE direct accordé.
**Raisons** : règles métier (dernier OWNER, auto-promotion, jetons) vérifiées côté base, audit atomique avec l'action, surface d'attaque réduite.
**Alternatives** : politiques d'écriture RLS (difficiles à auditer pour les règles de rôles) ; Edge Functions (latence, plus de code).
**Conséquences** : la logique vit en SQL (tests pgTAP/SQL nécessaires) ; les nouveaux produits réutilisent `is_member`/`has_role`.
