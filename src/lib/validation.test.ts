import { describe, expect, it } from "vitest";
import { isValidEmail, isValidFullName, isValidOrgName, isValidPassword, normalizeEmail } from "./validation";
import { toUserMessage, isAccessDenied } from "./errors";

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
  });
});
