# Sauvegarde et restauration
- Offre gratuite : pas de sauvegardes gérées → export régulier : `supabase db dump -f backup.sql` (schéma + données), conservé hors dépôt.
- Un projet gratuit inactif est mis en pause : restauration depuis le tableau de bord Supabase.
- Restauration : projet vierge, `psql < backup.sql`, puis vérifier la suite de tests de sécurité.
