/** Adresse publique de l'application : VITE_PUBLIC_APP_URL (https uniquement) sinon l'adresse courante. */
export function appBaseUrl(): string {
  const configured = (import.meta.env.VITE_PUBLIC_APP_URL as string | undefined)?.trim().replace(/\/+$/, "");
  return configured && /^https:\/\//i.test(configured) ? configured : window.location.origin;
}
