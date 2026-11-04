# Déploiement
1. Supabase : Auth → URL Configuration : Site URL et Redirect URLs = domaine de l'application ; activer la confirmation d'email ; mot de passe min. 10.
2. Variables d'environnement hébergeur : `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` (jamais `service_role`).
3. `npm run build` → publier `dist/` (Vercel/Netlify). Aucun déploiement sans validation explicite.
