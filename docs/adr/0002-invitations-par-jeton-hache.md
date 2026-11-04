# ADR-0002 — Invitations par jeton haché
**Choix** : jeton aléatoire 256 bits, seul le SHA-256 est stocké ; le jeton clair est renvoyé une seule fois à l'inviteur et placé dans le fragment (#) du lien ; acceptation liée à l'email confirmé du compte ; message d'erreur unique `invitation_invalid`.
**Raisons** : pas de jeton réutilisable en cas de fuite de base ; pas d'oracle sur l'existence/expiration ; pas de jeton dans les journaux d'accès.
**Alternatives** : envoi d'email par le serveur (hors Phase 1, pas de service d'email) ; lien magique Supabase.
**Conséquences** : l'inviteur transmet le lien lui-même ; l'envoi automatique d'email est une évolution future.
