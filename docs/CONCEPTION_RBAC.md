# Conception lot 1.2 — Rôles, permissions, directeur, établissements, propriété (ÉTAPE B)
Statut : VALIDÉE par le propriétaire du projet. Migrations 07 (catalogue + rôles modèles), 08 (postes, droits individuels, has_permission) 09 (établissements), 10 (invitations par poste) 11/11b (profils, vérification) et 12 (propriété, archivage) appliquées et testées ; 13 (audit étendu, événements de sécurité) : **toutes les migrations du lot 1.2 sont appliquées et testées côté base**. Reste : l'interface, la consolidation des scripts de test dans le dépôt, et la vérification en conditions réelles. Précision : les 13 rôles modèles sont globaux et non modifiables ; le fondateur crée ses rôles personnalisés à partir d'eux.

## 1. Principes
- Propriété ≠ rôle opérationnel : le propriétaire (fondateur) est identifié séparément ; un rôle ne peut jamais lui retirer cette qualité sauf transfert officiel.
- Autorisation = permission précise (`products.view`…), jamais un test sur le nom du rôle.
- Tout est vérifié en base : fonction unique `core_private.has_permission(org, permission, location default null)`, appelée par les politiques RLS et par les RPC.
- Consultation ≠ modification : le directeur reçoit toutes les permissions `*.view`, pas les permissions de gestion.
- Un utilisateur ne s'accorde jamais de droit : toutes les écritures passent par des RPC qui exigent `permissions.manage` (fondateur par défaut).

## 2. Modèle de données (additif ; tables actuelles conservées)
| Table | Rôle | Relations clés |
|---|---|---|
| `permissions` | catalogue global (code, description), initialisé par migration | — |
| `roles` | rôles par organisation ; `is_system` pour les modèles (Fondateur, Directeur, Administrateur, Secrétaire, Comptable, Caissier, Magasinier, Gestionnaire de stock, Resp. commercial, Resp. achats, Resp. livraisons, Livreur, Employé) ; rôles personnalisés | `organization_id` |
| `role_permissions` | permissions d'un rôle | `role_id`, `permission` |
| `member_roles` | rôle d'un membre, éventuellement limité à un établissement | `organization_id`, `user_id`, `role_id`, `location_id null` |
| `member_permissions` | accords/refus individuels (`allow`/`deny`) | idem |
| `organization_locations` | établissements (siège, magasin, entrepôt…) | `organization_id` |
| `organization_profiles` | infos légales : nom officiel/commercial, secteur, pays, ville, adresse, téléphone, email pro, site, devise (XOF par défaut), RCCM/IDU/NIF | 1–1 `organizations` |
| `organization_verifications` | états : EN_ATTENTE, EN_COURS, VERIFIEE, INFOS_DEMANDEES, REFUSEE ; document justificatif (stockage privé) | `organization_id` |
| `ownership_transfers` | transfert en 2 temps (proposé → accepté → confirmé), expiration | `organization_id`, `from_user`, `to_user` |
| `invitation_events` | historique des invitations | `invitation_id` |
| `security_events` | échecs d'accès, tentatives d'invitation invalides, etc. (sans secret) | `organization_id null` |
| `user_settings` | préférences personnelles | `user_id` |
Évolutions de tables existantes : `organization_invitations` (+ `role_id`, `location_id`, snapshot des permissions, expiration choisie) ; `audit_events` (+ type et id de ressource, anciennes/nouvelles valeurs, résultat, justification ; reste en ajout seul) ; `profiles` (+ prénom, nom, nom d'utilisateur unique) ; `organization_members.role` conservé comme « rôle de base » (OWNER/ADMIN/MEMBER) pendant la transition, puis supprimé.

## 3. Fonctions de contrôle (SECURITY DEFINER, `search_path` vide)
- `has_permission(org, perm, loc)` : membre actif ET e-mail confirmé ET (fondateur OU permission du rôle OU accord individuel) ET pas de refus individuel ET (permission sans périmètre OU établissement autorisé).
- `is_founder(org)`, `can_view_all(org)` (fondateur ou directeur).
- Chaque RPC sensible : refus par défaut, message d'erreur unique, ligne d'audit.

## 4. Catalogue de permissions (extrait ; liste complète dans la migration)
products.view/create/update/delete · prices.view/update · sales.view/create/update/cancel · expenses.view/create/update · stock.view/receive/adjust · deliveries.view_all/view_own/update_own · employees.view/invite/remove · permissions.manage · organization.settings.update · organization.owner.transfer · organization.delete · audit.view · reports.view.

## 5. Matrice des rôles (modèles par défaut, modifiables par le fondateur)
| Permission | Fondateur | Directeur | Administrateur | Caissier | Magasinier | Livreur | Employé |
|---|---|---|---|---|---|---|---|
| toutes les `*.view` (+ audit, rapports) | oui | **oui** | non (selon octroi) | non | non | non | non |
| employees.invite / prices.update | oui | selon octroi | selon octroi | non | non | non | non |
| permissions.manage, employees.remove, organization.settings.update | oui | **non** | non | non | non | non | non |
| organization.owner.transfer / organization.delete | oui (confirmation renforcée) | **non** | non | non | non | non | non |
| sales.create / sales.view (siennes) | oui | oui | octroi | oui | non | non | non |
| stock.receive / stock.adjust | oui | octroi | octroi | non | oui | non | non |
| deliveries.view_own / update_own | oui | oui | octroi | non | non | **oui** | non |

## 6. Stratégie RLS
- Lecture des tables métier : `has_permission(organization_id, '<table>.view')` ; lecture « siennes » : `created_by = utilisateur` ou affectation (livraisons).
- Aucune écriture directe : RPC uniquement (comme aujourd'hui).
- Retrait d'un membre : accès perdu immédiatement (la vérification d'appartenance est faite à chaque requête).
- Audit : lecture par `audit.view` ; jamais de modification.

## 7. Propriété
- Transfert : le fondateur propose, le destinataire accepte, le fondateur confirme avec nouvelle authentification et saisie du nom de l'organisation ; expiration ; tout est journalisé. Il y a toujours exactement un fondateur.
- Suppression d'organisation : réservée au fondateur, confirmation renforcée, **archivage logique** (pas d'effacement : l'audit est en ajout seul).
- Récupération en cas de perte d'accès : procédure manuelle de l'équipe HOMNEX avec vérification d'identité (hors code applicatif).

## 8. Parcours
1. Inscription → confirmation de l'e-mail (déjà imposée côté base) → choix : A. Créer une organisation (fondateur) ; B. Rejoindre avec un lien.
2. Invitation : poste, e-mail, établissement, permissions, expiration → le destinataire voit entreprise, invitant, poste, établissement, droits, expiration → accepte ou refuse.
3. Espace de travail : tableau de bord selon le rôle (fondateur, directeur, livreur, caissier, …) ; modules non autorisés masqués **et** refusés par la base.

## 9. Plan de migrations (chacune additive, testée par rollback avant d'être gardée)
07 catalogue de permissions + rôles modèles · 08 `member_roles`/`member_permissions` + `has_permission` + reprise des membres existants (OWNER→Fondateur, ADMIN→Administrateur, MEMBER→Employé) · 09 établissements · 10 invitations v2 + `invitation_events` · 11 profils, profil d'organisation, vérification · 12 transfert de propriété · 13 audit étendu + `security_events`.

## 10. Tests prévus
Scénarios 1 à 6 de la spécification en SQL (vrais rôles, rollback) : fondateur, directeur (lecture globale, refus de transfert/suppression/paramètres), isolation A/B, escalade de privilèges, invitation expirée/réutilisée, accès après retrait, sans authentification. **Limite honnête** : les scénarios livreur et caissière ne peuvent être testés qu'au niveau des permissions tant que les tables ventes/livraisons n'existent pas.

## 11. Décisions ouvertes
1. Tables métier (ventes, livraisons, stocks, clients) : proposées pour la phase suivante, après le RBAC.
2. Nombre de fondateurs : exactement un (propriété unique), les autres rôles de direction passent par des permissions.
3. Vérification d'entreprise : manuelle (aucune API officielle supposée) ; le statut « Vérifiée » ne peut être posé que par un administrateur de la plateforme HOMNEX, jamais par l'organisation.
