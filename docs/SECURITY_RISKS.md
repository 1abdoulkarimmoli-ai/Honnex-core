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
| 11 | Protection contre les mots de passe compromis (HaveIBeenPwned) désactivée dans Supabase Auth (alerte du linter) | Ouvert : à activer dans le tableau de bord Supabase (Auth → mots de passe) si l'offre le permet |
| 12 | 30 fonctions SECURITY DEFINER exécutables par `authenticated` (alerte WARN du linter) | Accepté : chacune contrôle l'identité et l'appartenance ; refus d'un non-membre testé sur 17 fonctions |
| 13 | Justificatifs d'entreprise : le chemin est validé mais le stockage privé (bucket et politiques) n'est pas encore créé | Ouvert |
| 14 | Aucun administrateur de plateforme défini : personne ne peut encore passer une vérification en « vérifiée » via l'API | À faire : insertion manuelle dans `platform_admins` par le propriétaire du projet |
| 15 | Authentification récente (transfert, archivage, restauration) lue dans le claim `amr` du jeton : testée avec jetons simulés uniquement | Ouvert : à vérifier avec une vraie session Supabase |
| 16 | Archivage logique uniquement : aucune purge définitive (le journal d'audit est conservé) ; restauration possible 30 jours | Décision à prendre : procédure de purge manuelle par la plateforme |
| 17 | Le drapeau `homnex.ownership_transfer` (réglage de session) autorise la rétrogradation du propriétaire pendant un transfert ; non modifiable via l'API (RPC seulement) | Accepté ; documenté |
| 18 | `security_events` ne consigne que les échecs qui ne lèvent pas d'erreur (essais d'invitation) ; les accès refusés par exception ne sont pas consignés | Ouvert : renvoyer l'erreur dans la réponse ou activer un journal externe |
| 19 | Un test de non-appartenance (« non-membre ») est désormais systématique ; le défaut NULL des contrôles d'autorisation a été corrigé (11b) | Surveiller : refaire ce test pour toute nouvelle fonction d'autorisation |
| 20 | Politique de contenu (CSP) non configurée sur l'application publique ; seuls des en-têtes de base sont posés (HTTPS forcé, pas de cadre, pas de référent) | Ouvert : ajouter une CSP après test (script inline de secours à retirer ou à signer) |
| 21 | Application publique non reliée à GitHub : déploiement manuel, pas de CI avant mise en production | Ouvert |
| 22 | `npm audit --omit=dev` (4 déc. 2026) : 2 vulnérabilités dans le code livré, toutes deux `react-router` / `react-router-dom` 6.x (1 élevée, 1 modérée) : redirections ouvertes (`<Link>`, `useNavigate`, `redirect()`), injection au chargement côté serveur (SSR), ReDoS dans la correspondance de routes. Analyse par lecture du code, sans test d'exploitation : application client seule (pas de SSR), pas de `redirect()`, chemins de navigation internes ou validés (jeton hexadécimal de 64 caractères) ; reste le ReDoS côté navigateur. Correction préparée : passage à `react-router-dom` ^7.18.7 (même API déclarative) | En cours : à valider par typecheck, lint, tests, build puis navigateur ; les autres vulnérabilités signalées par `npm audit` concernent des outils de développement non livrés |
