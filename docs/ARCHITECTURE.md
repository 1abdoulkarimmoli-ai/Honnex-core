# Architecture (Phase 1)
Navigateur (React) → Supabase Auth + PostgREST (clé anon) → PostgreSQL.

- `profiles` : 1 ligne par utilisateur Auth, créée par trigger. Modifiable : nom, téléphone, avatar (privilèges par colonne).
- `organizations`, `organization_members` (OWNER/ADMIN/MEMBER), `organization_invitations` (empreinte SHA-256 du jeton), `audit_events` (append-only).
- Schéma privé `core_private` : helpers d'autorisation (`current_uid`, `member_role`, `is_member`, `has_role`) et `log_event`, non exposé par l'API.
- RPC publiques (EXECUTE réservé à `authenticated`) : create_organization, update_organization, list_my_organizations, list_organization_members, create_invitation, list_invitations, revoke_invitation, accept_invitation, decline_invitation, change_member_role, remove_member, leave_organization.
- Règles : OWNER gère tout (rôles, retrait de n'importe qui, invitations ADMIN/MEMBER) ; ADMIN invite/révoque des MEMBER, retire des MEMBER, renomme l'organisation ; MEMBER lit. Le dernier OWNER est protégé par trigger.
- Les tables historiques du prototype commerce (`companies`, `products`, `sales`…) sont conservées intactes (hors périmètre).
