const LABELS: Record<string, string> = {
  OWNER: "Propriétaire",
  ADMIN: "Administrateur",
  MEMBER: "Membre",
};
const STATUS: Record<string, string> = {
  PENDING: "En attente",
  ACCEPTED: "Acceptée",
  DECLINED: "Refusée",
  REVOKED: "Révoquée",
  EXPIRED: "Expirée",
};

export function roleLabel(role: string): string {
  return LABELS[role] ?? role;
}
export function invitationStatusLabel(status: string): string {
  return STATUS[status] ?? status;
}
