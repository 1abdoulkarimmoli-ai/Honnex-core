import { useState, type FormEvent } from "react";
import { Navigate, useOutletContext } from "react-router-dom";
import { api, invitationLink } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { invitationStatusLabel, roleLabel } from "../lib/roles";
import { isLocalUrl, isValidEmail, normalizeEmail } from "../lib/validation";
import { ConfirmButton, Empty, ErrorBox, Loading, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

const DAYS = [1, 3, 7, 14, 30];

export function InvitationsPage() {
  const { org, access } = useOutletContext<OrgContext>();
  const admin = org.role === "OWNER" || org.role === "ADMIN" || access.permissions.includes("employees.invite");
  const isManager = access.is_founder; // seul le fondateur choisit le poste, l'établissement et la durée
  const invitations = useAsync(() => (admin ? api.listInvitations(org.id) : Promise.resolve([])), [org.id, admin]);
  const roles = useAsync(() => (admin ? api.listRoles(org.id) : Promise.resolve([])), [org.id, admin]);
  const locations = useAsync(() => (admin && isManager ? api.listLocations(org.id) : Promise.resolve([])), [org.id, admin, isManager]);
  const [email, setEmail] = useState("");
  const [position, setPosition] = useState("");
  const [location, setLocation] = useState("");
  const [days, setDays] = useState("7");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [ok, setOk] = useState<string | null>(null);
  const [link, setLink] = useState<string | null>(null);
  if (!admin) return <Navigate to={`/organisations/${org.id}`} replace />;

  const available = (roles.data ?? []).filter((r) => r.code !== "FOUNDER" && (isManager || r.code === "EMPLOYEE"));
  const employeeId = (roles.data ?? []).find((r) => r.code === "EMPLOYEE")?.id ?? "";
  const effectivePosition = position || employeeId;
  const selected = (roles.data ?? []).find((r) => r.id === effectivePosition);
  const activeLocations = (locations.data ?? []).filter((l) => l.is_active);
  const showLocation = isManager && selected?.code !== "DIRECTOR" && activeLocations.length > 0;

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null); setOk(null); setLink(null);
    if (!isValidEmail(email)) return setError("Adresse email invalide.");
    if (!effectivePosition) return setError("Choisissez un poste.");
    setBusy(true);
    try {
      const res = await api.createPositionInvitation(
        org.id, normalizeEmail(email), effectivePosition, showLocation && location ? location : null, [], isManager ? Number(days) : 7);
      setLink(invitationLink(res[0].invitation_token));
      setOk("Invitation créée. Copiez le lien ci-dessous : il ne sera plus affiché.");
      setEmail("");
      await invitations.reload();
    } catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }
  async function revoke(id: string) {
    setError(null); setOk(null);
    try { await api.revokeInvitation(id); setOk("Invitation révoquée."); await invitations.reload(); } catch (e) { setError(toUserMessage(e)); }
  }
  return (
    <div>
      <h2>Inviter un membre</h2>
      <form onSubmit={submit} noValidate className="card">
        <label>Email de la personne invitée<input type="email" value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        <label>Poste proposé
          <select value={effectivePosition} onChange={(e) => setPosition(e.target.value)} disabled={!isManager}>
            {available.map((r) => <option key={r.id} value={r.id}>{r.name}</option>)}
          </select>
        </label>
        {showLocation && (
          <label>Établissement (facultatif)
            <select value={location} onChange={(e) => setLocation(e.target.value)}>
              <option value="">Toute l'organisation</option>
              {activeLocations.map((l) => <option key={l.id} value={l.id}>{l.name}</option>)}
            </select>
          </label>
        )}
        {isManager && (
          <label>Durée de validité
            <select value={days} onChange={(e) => setDays(e.target.value)}>
              {DAYS.map((d) => <option key={d} value={String(d)}>{d} jour{d > 1 ? "s" : ""}</option>)}
            </select>
          </label>
        )}
        {!isManager && <p className="muted">Vous pouvez inviter un employé simple. Le choix du poste est réservé au fondateur.</p>}
        <ErrorBox message={error} /><SuccessBox message={ok} />
        {link && <input readOnly value={link} aria-label="Lien d'invitation" onFocus={(e) => e.currentTarget.select()} />}
        {link && isLocalUrl(link) && (
          <p role="alert" className="alert error">
            Attention : cette adresse (localhost) ne s'ouvre que sur cet appareil, tant que l'application y tourne.
            Pour inviter quelqu'un d'autre, l'application doit être publiée à une adresse publique.
          </p>
        )}
        <button disabled={busy}>{busy ? "Création…" : "Créer l'invitation"}</button>
      </form>
      <h2>Invitations</h2>
      <ErrorBox message={invitations.errorMessage} />
      {invitations.loading && !invitations.data ? <Loading /> : !invitations.data || invitations.data.length === 0 ? <Empty>Aucune invitation.</Empty> : (
        <ul className="list">
          {invitations.data.map((i) => (
            <li key={i.id} className="row">
              <div className="row-info">
                <strong>{i.email}</strong>
                <span className="muted">
                  {i.position_name ?? roleLabel(i.role)}{i.location_name ? ` · ${i.location_name}` : ""} · {invitationStatusLabel(i.status)} · expire le {new Date(i.expires_at).toLocaleDateString("fr-FR")}
                </span>
              </div>
              <div className="row-actions">
                {i.status === "PENDING" && (org.role === "OWNER" || i.role === "MEMBER") && <ConfirmButton label="Révoquer" onConfirm={() => revoke(i.id)} />}
              </div>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
