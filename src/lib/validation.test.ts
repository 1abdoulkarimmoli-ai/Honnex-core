import { describe, expect, it } from "vitest";
import { extractInvitationToken, isLocalUrl, isValidEmail, isValidFullName, isValidOrgName, isValidPassword, normalizeEmail, orgNameError } from "./validation";
import { toUserMessage, isAccessDenied, hasCode } from "./errors";

describe("validation", () => {
  it("normalise et valide les emails", () => {
    expect(normalizeEmail("  Test@Example.COM ")).toBe("test@example.com");
    expect(isValidEmail("a@b.co")).toBe(true);
    expect(isValidEmail("pas-un-email")).toBe(false);
    expect(isValidEmail("a b@c.de")).toBe(false);
  });
  it("exige un mot de passe de 10 à 72 caractères", () => {
    expect(isValidPassword("court")).toBe(false);
    expect(isValidPassword("x".repeat(10))).toBe(true);
    expect(isValidPassword("x".repeat(73))).toBe(false);
  });
  it("valide les noms", () => {
    expect(isValidOrgName("A")).toBe(false);
    expect(isValidOrgName("Boutique A")).toBe(true);
    expect(isValidFullName("   ")).toBe(false);
  });
});

describe("erreurs", () => {
  it("traduit les codes serveur", () => {
    expect(toUserMessage({ message: "last_owner" })).toContain("propriétaire");
    expect(toUserMessage({ message: "inconnu" })).toBe("Une erreur est survenue. Réessayez.");
    expect(isAccessDenied({ message: "access_denied" })).toBe(true);
    expect(toUserMessage({ message: "invalid_name_link" })).toContain("lien");
    expect(toUserMessage({ message: "invalid_name" })).toContain("entre 2 et 100");
  });
});

const TOKEN = "a".repeat(64);
describe("invitations et noms", () => {
  it("extrait le jeton d'un lien ou d'un jeton collé", () => {
    expect(extractInvitationToken(`https://exemple.test/invitation#token=${TOKEN}`)).toBe(TOKEN);
    expect(extractInvitationToken(`  ${TOKEN.toUpperCase()}  `)).toBe(TOKEN);
    expect(extractInvitationToken("https://exemple.test/invitation#token=abc")).toBeNull();
    expect(extractInvitationToken("Karim")).toBeNull();
  });
  it("refuse un lien comme nom d'organisation", () => {
    expect(orgNameError("Karim SARL")).toBeNull();
    expect(orgNameError("Boutique A.B. Plus")).toBeNull();
    expect(orgNameError("http://127.0.0.1:4173/organisations/x")).toContain("lien");
    expect(orgNameError(`https://exemple.test/invitation#token=${TOKEN}`)).toContain("invitation");
    expect(isValidOrgName("www.exemple.com")).toBe(false);
  });
});

describe("nouveaux codes d'erreur", () => {
  it("traduit les erreurs des postes et des invitations", () => {
    expect(toUserMessage({ message: "too_many_attempts" })).toContain("essais");
    expect(toUserMessage({ message: "use_ownership_transfer" })).toContain("transfert");
    expect(toUserMessage({ message: "recent_login_required" })).toContain("connexion récente");
    expect(toUserMessage({ message: "last_owner" })).toContain("transférez");
  });
});

describe("adresses locales", () => {
  it("détecte les adresses qui ne fonctionnent que sur l'appareil", () => {
    expect(isLocalUrl("http://127.0.0.1:4173/invitation#token=x")).toBe(true);
    expect(isLocalUrl("http://localhost:5173/")).toBe(true);
    expect(isLocalUrl("http://192.168.1.20:4173/x")).toBe(true);
    expect(isLocalUrl("https://homnex.exemple.ci/invitation")).toBe(false);
    expect(isLocalUrl("https://localhost.exemple.ci/")).toBe(false);
  });
});

describe("codes d'erreur", () => {
  it("détecte un code précis", () => {
    expect(hasCode({ message: "recent_login_required" }, "recent_login_required")).toBe(true);
    expect(hasCode({ message: "autre" }, "recent_login_required")).toBe(false);
    expect(toUserMessage({ message: "profile_incomplete" })).toContain("raison sociale");
  });
});
