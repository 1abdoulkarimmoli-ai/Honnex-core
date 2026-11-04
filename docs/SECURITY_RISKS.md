# Registre des risques de sécurité
| # | Risque | Statut |
|---|--------|--------|
| 1 | Avertissements du linter Supabase « SECURITY DEFINER exécutable par authenticated » (12 RPC) | Accepté : voulu, chaque RPC contrôle l'identité et le rôle ; couvert par les tests |
| 2 | `organization_invitations` : RLS sans politique | Voulu : accès par RPC uniquement |
| 3 | Tables historiques commerce : RLS récursive (inutilisables) | Ouvert : à migrer avant HOMNEX Business (ADR-0003) |
| 4 | Pas d'envoi d'email d'invitation | Ouvert : lien copié manuellement |
| 5 | Pas de limitation de débit applicative sur les RPC (hors quotas : 20 orgs/utilisateur, 100 invitations en attente/org) | Ouvert |
| 6 | Un JWT d'utilisateur banni reste valide ≤ durée du jeton côté Auth, mais les RPC/RLS le refusent immédiatement | Atténué |
| 7 | Suppression d'un compte = bloquée s'il est dernier OWNER | Voulu |
| 8 | Front-end non compilé/linté/testé dans l'environnement de rédaction ; CI jamais exécutée | Ouvert |
| 9 | Suppression d'organisation non implémentée (audit `on delete restrict`) | Décision à prendre |
| 10 | Pas d'environnement isolé (branche) : migrations testées directement sur HOMNEX vide | Ouvert |
