import { useState, type FormEvent } from "react";
import { useOutletContext } from "react-router-dom";
import { api } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { looksLikeLink } from "../lib/validation";
import { Empty, ErrorBox, Loading, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

const KINDS: Record<string, string> = { HQ: "Siège", STORE: "Magasin", WAREHOUSE: "Entrepôt", AGENCY: "Agence", OTHER: "Autre" };

export function LocationsPage() {
  const { org, access } = useOutletContext<OrgContext>();
  const canManage = access.is_founder || access.permissions.includes("locations.manage");
  const locs = useAsync(() => api.listLocations(org.id), [org.id]);
  const [name, setName] = useState("");
  const [kind, setKind] = useState("STORE");
  const [city, setCity] = useState("");
  const [address, setAddress] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [ok, setOk] = useState<string | null>(null);

  async function create(e: FormEvent) {
    e.preventDefault(); setError(null); setOk(null);
    const n = name.trim();
    if (n.length < 2 || n.length > 80) return setError("Le nom doit contenir entre 2 et 80 caractères.");
    if (looksLikeLink(n)) return setError("Le nom ne peut pas être un lien internet.");
    setBusy(true);
    try {
      await api.createLocation(org.id, n, kind, city.trim() || null, address.trim() || null);
      setOk("Établissement créé."); setName(""); setCity(""); setAddress("");
      await locs.reload();
    } catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }
  async function toggle(id: string, active: boolean) {
    setError(null); setOk(null);
    try { await api.setLocationActive(org.id, id, active); setOk(active ? "Établissement réactivé." : "Établissement désactivé."); await locs.reload(); }
    catch (err) { setError(toUserMessage(err)); }
  }
  return (
    <div>
      <h2>Établissements</h2>
      <ErrorBox message={locs.errorMessage ?? error} /><SuccessBox message={ok} />
      {locs.loading && !locs.data ? <Loading /> : !locs.data || locs.data.length === 0 ? <Empty>Aucun établissement.</Empty> : (
        <ul className="list">
          {locs.data.map((l) => (
            <li key={l.id} className="row">
              <div className="row-info">
                <strong>{l.name}</strong>
                <span className="muted">{KINDS[l.kind] ?? l.kind}{l.city ? ` · ${l.city}` : ""}{l.address ? ` · ${l.address}` : ""}{l.is_active ? "" : " · inactif"}</span>
              </div>
              {canManage && (
                <div className="row-actions">
                  <button type="button" onClick={() => void toggle(l.id, !l.is_active)}>{l.is_active ? "Désactiver" : "Réactiver"}</button>
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
      {canManage && (
        <form onSubmit={create} noValidate className="card">
          <h3>Nouvel établissement</h3>
          <label>Nom<input value={name} onChange={(e) => setName(e.target.value)} /></label>
          <label>Type
            <select value={kind} onChange={(e) => setKind(e.target.value)}>
              {Object.entries(KINDS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            </select>
          </label>
          <label>Ville (facultatif)<input value={city} onChange={(e) => setCity(e.target.value)} /></label>
          <label>Adresse (facultatif)<input value={address} onChange={(e) => setAddress(e.target.value)} /></label>
          <button disabled={busy}>{busy ? "Création…" : "Créer l'établissement"}</button>
        </form>
      )}
    </div>
  );
}
