import { useEffect, useState, type FormEvent } from "react";
import { useOutletContext } from "react-router-dom";
import { api, type OrgProfile } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { ErrorBox, Loading, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

const STATUS: Record<string, string> = {
  NOT_SUBMITTED: "Non soumise", PENDING: "En attente de vérification", IN_REVIEW: "Vérification en cours",
  VERIFIED: "Vérifiée", INFO_REQUESTED: "Informations complémentaires demandées", REFUSED: "Refusée", REJECTED: "Refusée",
};
const FIELDS: { key: keyof OrgProfile; label: string }[] = [
  { key: "legal_name", label: "Raison sociale" }, { key: "trade_name", label: "Nom commercial" },
  { key: "sector", label: "Secteur d'activité" }, { key: "business_type", label: "Type d'entreprise" },
  { key: "country", label: "Pays (code à 2 lettres)" }, { key: "city", label: "Ville" }, { key: "address", label: "Adresse" },
  { key: "phone", label: "Téléphone professionnel" }, { key: "email", label: "E-mail professionnel" },
  { key: "website", label: "Site internet (https://…)" }, { key: "logo_url", label: "Logo (adresse https://…)" },
  { key: "currency", label: "Devise (code à 3 lettres)" }, { key: "registration_number", label: "Numéro d'enregistrement" },
  { key: "description", label: "Description" },
];

export function CompanyPage() {
  const { org, access } = useOutletContext<OrgContext>();
  const canEdit = access.is_founder || access.permissions.includes("organization.settings.update");
  const state = useAsync(async () => {
    const profile = await api.getOrganizationProfile(org.id);
    const verification = await api.getVerificationStatus(org.id);
    return { profile, verification };
  }, [org.id]);
  const [form, setForm] = useState<Record<string, string>>({});
  const [regType, setRegType] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [ok, setOk] = useState<string | null>(null);

  useEffect(() => {
    if (!state.data) return;
    const p = state.data.profile as unknown as Record<string, unknown>;
    const next: Record<string, string> = {};
    for (const f of FIELDS) next[f.key] = typeof p[f.key] === "string" ? (p[f.key] as string) : "";
    setForm(next);
    setRegType(state.data.profile.registration_type ?? "");
  }, [state.data]);

  async function save(e: FormEvent) {
    e.preventDefault(); setError(null); setOk(null);
    const data: Record<string, string | null> = {};
    for (const f of FIELDS) {
      const v = (form[f.key] ?? "").trim();
      if ((f.key === "country" || f.key === "currency") && v === "") continue; // valeurs par défaut conservées
      data[f.key] = v === "" ? null : v;
    }
    data.registration_type = regType === "" ? null : regType;
    setBusy(true);
    try { await api.updateOrganizationProfile(org.id, data); setOk("Profil de l'entreprise enregistré."); await state.reload(); }
    catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }
  async function submitVerification() {
    setError(null); setOk(null); setBusy(true);
    try { await api.submitVerification(org.id); setOk("Demande de vérification envoyée."); await state.reload(); }
    catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }

  if (state.loading && !state.data) return <Loading />;
  const v = state.data?.verification;
  const status = v?.status ?? "NOT_SUBMITTED";
  const canSubmit = canEdit && ["NOT_SUBMITTED", "INFO_REQUESTED", "REJECTED"].includes(status);
  return (
    <div>
      <h2>Entreprise</h2>
      <ErrorBox message={state.errorMessage ?? error} /><SuccessBox message={ok} />
      <div className="card">
        <h3>Vérification de l'entreprise</h3>
        <p>Statut : <span className="badge">{STATUS[status] ?? status}</span></p>
        {v?.note && <p className="alert error">{v.note}</p>}
        <p className="muted">Il n'existe pas de vérification automatique : l'équipe HOMNEX instruit chaque dossier à la main. Une entreprise n'est jamais affichée « vérifiée » sans cette instruction.</p>
        {canSubmit && <button type="button" disabled={busy} onClick={() => void submitVerification()}>Envoyer pour vérification</button>}
      </div>
      <form onSubmit={save} noValidate className="card">
        <h3>Informations de l'entreprise</h3>
        {FIELDS.map((f) => (
          <label key={f.key}>{f.label}
            <input value={form[f.key] ?? ""} disabled={!canEdit} onChange={(e) => setForm({ ...form, [f.key]: e.target.value })} />
          </label>
        ))}
        <label>Type d'enregistrement
          <select value={regType} disabled={!canEdit} onChange={(e) => setRegType(e.target.value)}>
            <option value="">—</option><option value="RCCM">RCCM</option><option value="IDU">IDU</option>
            <option value="NIF">Numéro d'identification fiscale</option><option value="OTHER">Autre</option>
          </select>
        </label>
        {canEdit ? <button disabled={busy}>{busy ? "Enregistrement…" : "Enregistrer"}</button> : <p className="muted">Lecture seule : seules les personnes autorisées modifient ces informations.</p>}
      </form>
    </div>
  );
}
