export const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const LINK_RE = /(https?:\/\/|www\.|:\/\/)/i;
const TOKEN_RE = /^[0-9a-f]{64}$/i;

export function normalizeEmail(v: string): string {
  return v.trim().toLowerCase();
}
export function isValidEmail(v: string): boolean {
  const e = normalizeEmail(v);
  return e.length >= 5 && e.length <= 254 && EMAIL_RE.test(e);
}
export function isValidPassword(v: string): boolean {
  return v.length >= 10 && v.length <= 72;
}
export function isValidFullName(v: string): boolean {
  const n = v.trim();
  return n.length >= 1 && n.length <= 120;
}

export function looksLikeLink(v: string): boolean {
  return LINK_RE.test(v);
}

/** Extrait le jeton d'un lien d'invitation (…#token=<64 hex>) ou d'un jeton collé tel quel. */
export function extractInvitationToken(input: string): string | null {
  const v = input.trim();
  if (TOKEN_RE.test(v)) return v.toLowerCase();
  const m = /[#?&]token=([^&\s]+)/i.exec(v);
  if (!m) return null;
  let t: string;
  try {
    t = decodeURIComponent(m[1]);
  } catch {
    return null;
  }
  return TOKEN_RE.test(t) ? t.toLowerCase() : null;
}

/** Message d'erreur pour un nom d'organisation, ou null s'il est valide. */
export function orgNameError(v: string): string | null {
  const n = v.trim();
  if (extractInvitationToken(n) !== null || /token=/i.test(n)) {
    return "Ceci est un lien d'invitation, pas un nom. Pour rejoindre une organisation, utilisez « Rejoindre avec un lien » sur la page Mes organisations.";
  }
  if (looksLikeLink(n)) return "Le nom ne peut pas être un lien internet.";
  if (n.length < 2 || n.length > 100) return "Le nom doit contenir entre 2 et 100 caractères.";
  return null;
}
export function isValidOrgName(v: string): boolean {
  return orgNameError(v) === null;
}

/** Vrai si l'adresse ne fonctionne que sur l'appareil (ou le réseau local) où l'application tourne. */
export function isLocalUrl(u: string): boolean {
  return /^https?:\/\/(localhost|127\.\d+\.\d+\.\d+|0\.0\.0\.0|10\.\d+\.\d+\.\d+|192\.168\.\d+\.\d+|172\.(1[6-9]|2\d|3[01])\.\d+\.\d+)(:\d+)?(\/|$)/i.test(u.trim());
}
