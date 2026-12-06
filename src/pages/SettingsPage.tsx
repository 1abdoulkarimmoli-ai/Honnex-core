import { useState, type FormEvent } from "react";
import { useOutletContext } from "react-router-dom";
import { api } from "../lib/api";
import { toUserMessage } from "../lib/errors";
import { orgNameError } from "../lib/validation";
import { ErrorBox, SuccessBox } from "../components/ui";
import { ArchiveSection, OwnershipSection } from "./SensitiveActions";
import type { OrgContext } from "./OrgLayout";

export function SettingsPage() {
  const { org, reloadOrg } = useOutletContext<OrgContext>();
  const canEdit = org.role === "OWNER" || org.role === "ADMIN";
  const [name, setName] = useState(org.name); const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);
  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null); setOk(null);
    const nameError = orgNameError(name);
    if (nameError) return setError(nameError);
    setBusy(true);
    try { await api.updateOrganization(org.id, name.trim()); setOk("Organisation mise à jour."); await reloadOrg(); }
    catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }
  return (
    <div>
    <div className="card narrow"><h2>Paramètres</h2>
      <form onSubmit={submit} noValidate>
        <label>Nom<input value={name} disabled={!canEdit} onChange={(e) => setName(e.target.value)} /></label>
        <label>Identifiant (non modifiable)<input value={org.slug} disabled /></label>
        <ErrorBox message={error} /><SuccessBox message={ok} />
        {canEdit ? <button disabled={busy}>{busy ? "Enregistrement…" : "Enregistrer"}</button> : <p className="muted">Réservé aux propriétaires et administrateurs.</p>}
      </form>
    </div>
    <OwnershipSection />
    <ArchiveSection />
    </div>
  );
}
