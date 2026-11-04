# ADR-0003 — Tables historiques conservées
**Constat** : le projet contenait déjà 8 tables « commerce » (vides) dont la RLS `companies`/`company_members` provoque une récursion infinie (erreur 42P17 vérifiée).
**Choix** : ne rien supprimer ; créer le noyau en parallèle ; retirer seulement les privilèges inutiles (anon, TRUNCATE/REFERENCES/TRIGGER).
**Conséquences** : au démarrage de HOMNEX Business, migrer ces tables vers `organization_id` et réécrire leurs politiques avec `core_private.is_member`.
