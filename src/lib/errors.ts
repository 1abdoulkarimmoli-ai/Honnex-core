const MESSAGES: Record<string, string> = {
  not_authenticated: "Accès impossible : session expirée, compte désactivé ou e-mail non confirmé. Reconnectez-vous ou confirmez votre e-mail.",
  access_denied: "Accès refusé.",
  owner_required: "Cette action est réservée au propriétaire.",
  invalid_name: "Le nom doit contenir entre 2 et 100 caractères.",
  invalid_name_link: "Le nom ne peut pas être un lien internet.",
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
  last_owner: "Une organisation doit garder au moins un propriétaire : transférez d'abord la propriété.",
  too_many_attempts: "Trop d'essais invalides. Patientez quelques minutes avant de réessayer.",
  founder_role_reserved: "Le poste de fondateur ne peut pas être attribué.",
  role_not_found: "Poste introuvable.",
  location_not_found: "Établissement introuvable ou inactif.",
  global_role_cannot_be_scoped: "Ce poste ne peut pas être limité à un établissement.",
  owner_position_fixed: "Le poste du fondateur ne peut pas être modifié.",
  founder_only_permission: "Cette permission est réservée au fondateur.",
  use_ownership_transfer: "Pour changer de propriétaire, utilisez le transfert de propriété.",
  invalid_duration: "Durée invalide (1 à 30 jours).",
  organization_archived: "Cette organisation est archivée.",
  recent_login_required: "Reconnectez-vous puis réessayez : une connexion récente est exigée.",
  confirmation_mismatch: "Le nom saisi ne correspond pas à celui de l'organisation.",
  transfer_not_open: "Ce transfert n'est plus ouvert.",
  transfer_already_open: "Un transfert de propriété est déjà en cours.",
  invalid_target: "Destinataire invalide.",
  profile_incomplete: "Renseignez d'abord la raison sociale, le type et le numéro d'enregistrement.",
  already_verified: "L'entreprise est déjà vérifiée.",
  verification_already_open: "Une vérification est déjà en cours.",
  location_name_taken: "Un établissement porte déjà ce nom.",
  invalid_kind: "Type d'établissement invalide.",
  invalid_website: "Le site web doit commencer par https://.",
  invalid_logo_url: "L'adresse du logo doit commencer par https://.",
  invalid_phone: "Numéro de téléphone invalide.",
  invalid_country: "Pays invalide (code à 2 lettres, ex. CI).",
  invalid_currency: "Devise invalide (code à 3 lettres, ex. XOF).",
  invalid_registration_type: "Type d'enregistrement invalide.",
  invalid_registration_number: "Numéro d'enregistrement invalide (3 à 50 caractères).",
  invalid_legal_name: "Raison sociale invalide (2 à 120 caractères).",
  invalid_trade_name: "Nom commercial invalide (2 à 120 caractères).",
  invalid_description: "Description trop longue (1000 caractères maximum).",
  invalid_limit: "Limite invalide.",
  retention_expired: "Le délai de restauration de 30 jours est dépassé.",
};

export function toUserMessage(err: unknown): string {
  const raw = typeof err === "object" && err !== null && "message" in err ? String((err as { message: unknown }).message) : "";
  // Codes les plus longs d'abord : « invalid_name_link » doit l'emporter sur « invalid_name ».
  for (const key of Object.keys(MESSAGES).sort((a, b) => b.length - a.length)) {
    if (raw.includes(key)) return MESSAGES[key];
  }
  return "Une erreur est survenue. Réessayez.";
}

export function isAccessDenied(err: unknown): boolean {
  const raw = typeof err === "object" && err !== null && "message" in err ? String((err as { message: unknown }).message) : "";
  return raw.includes("access_denied");
}

/** Vrai si l'erreur contient ce code serveur (ex. « recent_login_required »). */
export function hasCode(err: unknown, code: string): boolean {
  const raw = typeof err === "object" && err !== null && "message" in err ? String((err as { message: unknown }).message) : "";
  return raw.includes(code);
}
