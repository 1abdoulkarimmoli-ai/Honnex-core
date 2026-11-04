const MESSAGES: Record<string, string> = {
  not_authenticated: "Votre session a expiré ou votre compte est désactivé. Reconnectez-vous.",
  access_denied: "Accès refusé.",
  owner_required: "Cette action est réservée au propriétaire.",
  invalid_name: "Le nom doit contenir entre 2 et 100 caractères.",
  invalid_slug: "Identifiant invalide (3 à 40 caractères : a-z, 0-9, tirets).",
  slug_taken: "Cet identifiant est déjà utilisé.",
  invalid_email: "Adresse email invalide.",
  invalid_role: "Rôle invalide.",
  already_member: "Cette personne est déjà membre.",
  invitation_pending: "Une invitation est déjà en attente pour cet email.",
  invitation_limit_reached: "Trop d'invitations en attente.",
  invitation_invalid: "Invitation invalide, expirée, déjà utilisée ou destinée à un autre compte.",
  invitation_not_pending: "Cette invitation n'est plus en attente.",
  member_not_found: "Membre introuvable.",
  use_leave_organization: "Pour vous retirer vous-même, utilisez « Quitter l'organisation ».",
  organization_limit_reached: "Limite d'organisations atteinte.",
  last_owner: "Une organisation doit garder au moins un propriétaire.",
};

export function toUserMessage(err: unknown): string {
  const raw = typeof err === "object" && err !== null && "message" in err ? String((err as { message: unknown }).message) : "";
  for (const key of Object.keys(MESSAGES)) {
    if (raw.includes(key)) return MESSAGES[key];
  }
  return "Une erreur est survenue. Réessayez.";
}

export function isAccessDenied(err: unknown): boolean {
  const raw = typeof err === "object" && err !== null && "message" in err ? String((err as { message: unknown }).message) : "";
  return raw.includes("access_denied");
}
