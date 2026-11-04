# HOMNEX CORE — Phase 1

Noyau commun : identité, organisations multi-tenant, membres/invitations, rôles (OWNER/ADMIN/MEMBER), isolation par RLS, journal d'audit. Monolithe modulaire : React + Vite + TypeScript + Supabase (PostgreSQL).

## Installation
```bash
npm install   # génère package-lock.json : à commiter (puis la CI utilise npm ci)
cp .env.example .env   # renseigner VITE_SUPABASE_URL et VITE_SUPABASE_ANON_KEY (clé anon publique uniquement)
npm run dev
```
Contrôles : `npm run typecheck`, `npm run lint`, `npm test`, `npm run build` (exécutés par `.github/workflows/ci.yml`).

## Base de données
Projet Supabase `HOMNEX` (réf. `nkdciwsjhbcfmedzexoi`). Les migrations `core_01` à `core_04` sont appliquées (voir `docs/MIGRATIONS.md`).
Toutes les écritures du noyau passent par des RPC `SECURITY DEFINER` ; les tables ne sont lisibles que par `SELECT` sous RLS.

## Documentation
`docs/ARCHITECTURE.md`, `docs/adr/`, `docs/MIGRATIONS.md`, `docs/TESTS.md`, `docs/DEPLOYMENT.md`, `docs/BACKUP_RESTORE.md`, `docs/SECURITY_RISKS.md`, `CONTRIBUTING.md`.

## Hors périmètre Phase 1
Caisse, ventes, stocks, clients, fournisseurs, dépenses, livraison, paiements, facturation, Learn, Agriculture, IA métier, microservices, marketplace.
