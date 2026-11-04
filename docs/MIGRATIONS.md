# Guide des migrations
Fichiers dans `supabase/migrations/` (mêmes versions que l'historique distant du projet `HOMNEX`) :
`20261002163555_create_homnex_core_schema` (historique : profils + prototype commerce, exportée), puis `20261031082500_core_01…`, `…082532_core_02…`, `…082630_core_03…`, `…082638_core_04…` (additives).
- Base neuve : `supabase db push` rejoue les 5 fichiers dans l'ordre (la 01 et la 04 supposent les tables de la migration historique).
- HOMNEX (déjà à jour) : ne rien rejouer.
- Règles : une migration = un changement, non destructive, testée avant application distante, jamais modifiée après application.
- Non vérifié : le rejeu des 5 fichiers sur une base vierge n'a pas été exécuté (pas de base jetable ni de CLI disponible) ; à valider avec `supabase db reset` en local.
