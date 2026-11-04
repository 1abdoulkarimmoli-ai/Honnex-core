export const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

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
export function isValidOrgName(v: string): boolean {
  const n = v.trim();
  return n.length >= 2 && n.length <= 100;
}
export function isValidFullName(v: string): boolean {
  const n = v.trim();
  return n.length >= 1 && n.length <= 120;
}
