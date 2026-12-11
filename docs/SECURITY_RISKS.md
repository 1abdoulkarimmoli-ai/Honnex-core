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
| 15 | Authentification récente lue dans le claim `amr` du jeton : **vérifiée avec une vraie session pour l'archivage et la restauration** ; conclusion de transfert non essayée en conditions réelles | Partiellement fermé |
| 16 | Archivage logique uniquement : aucune purge définitive (le journal d'audit est conservé) ; restauration possible 30 jours | Décision à prendre : procédure de purge manuelle par la plateforme |
| 17 | Le drapeau `homnex.ownership_transfer` (réglage de session) autorise la rétrogradation du propriétaire pendant un transfert ; non modifiable via l'API (RPC seulement) | Accepté ; documenté |
| 18 | `security_events` ne consigne que les échecs qui ne lèvent pas d'erreur (essais d'invitation) ; les accès refusés par exception ne sont pas consignés | Ouvert : renvoyer l'erreur dans la réponse ou activer un journal externe |
| 19 | Un test de non-appartenance (« non-membre ») est désormais systématique ; le défaut NULL des contrôles d'autorisation a été corrigé (11b) | Surveiller : refaire ce test pour toute nouvelle fonction d'autorisation |
| 20 | Politique de contenu (CSP) non configurée sur l'application publique ; seuls des en-têtes de base sont posés (HTTPS forcé, pas de cadre, pas de référent) | Ouvert : ajouter une CSP après test (script inline de secours à retirer ou à signer) |
| 21 | Application publique non reliée à GitHub : déploiement manuel, pas de CI avant mise en production | Ouvert |
| 22 | `npm audit --omit=dev` signalait 2 vulnérabilités dans `react-router-dom` 6.x (redirections ouvertes, SSR, ReDoS). Corrigé le 5 déc. 2026 par le passage à ^7.18.7 : `npm audit --omit=dev` → 0 vulnérabilité ; typecheck, lint, 9 tests et build réussis sur le téléphone ; build Vercel réussi et publié. Les ~14 autres alertes de `npm audit` concernent des outils de développement non livrés (non analysées en détail) | Corrigé ; test navigateur de la version 7 confirmé par le propriétaire (5 déc. 2026) |
| 23 | Protection contre les mots de passe compromis (HaveIBeenPwned) **indisponible** dans l'offre actuelle : l'option « Prevent use of leaked passwords » n'apparaît pas (constat du propriétaire, 5 déc. 2026 ; alerte Supabase `auth_leaked_password_protection` confirmée). Atténuation : mot de passe de 10 à 72 caractères exigé à l'inscription | Risque accepté ; à activer si l'offre change |
| 24 | Site URL et Redirect URLs Supabase réglés sur https://homnex-core.vercel.app (déclaré par le propriétaire, non vérifiable avec les outils disponibles) | À vérifier lors d'un test de confirmation d'e-mail et de réinitialisation de mot de passe |
| 25 | CI GitHub verte (déclaré), mais workflow non relu : on ignore ce qu'il vérifie et si un contrôle échoue réellement quand une erreur est détectée | Ouvert : lister les étapes du workflow, puis tester avec une erreur volontaire sur une branche jetable |
