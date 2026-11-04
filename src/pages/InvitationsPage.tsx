import { useState, type FormEvent } from "react";
import { Navigate, useOutletContext } from "react-router-dom";
import { api, invitationLink, type Role } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { isValidEmail, normalizeEmail } from "../lib/validation";
import { ConfirmButton, Empty, ErrorBox, Loading, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

export function InvitationsPage() {
  const { org } = useOutletContext<OrgContext>();
  const admin = org.role === "OWNER" || org.role === "ADMIN";
  const { data, loading, errorMessage, reload } = useAsync(() => (admin ? api.listInvitations(org.id) : Promise.resolve([])), [org.id, admin]);
  const [email, setEmail] = useState(""); const [role, setRole] = useState<Role>("MEMBER");
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null);
  const [ok, setOk] = useState<string | null>(null); const [link, setLink] = useState<string | null>(null);
  if (!admin) return <Navigate to={`/organisations/${org.id}`} replace />;

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null); setOk(null); setLink(null);
    if (!isValidEmail(email)) return setError("Adresse email invalide.");
    setBusy(true);
    try {
      const res = await api.createInvitation(org.id, normalizeEmail(email), role);
      setLink(invitationLink(res[0].invitation_token)); setOk("Invitation créée. Copiez le lien ci-dessous : il ne sera plus affiché."); setEmail(""); await reload();
    } catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }
  async function revoke(id: string) {
    setError(null); setOk(null);
    try { await api.revokeInvitation(id); setOk("Invitation révoquée."); await reload(); } catch (e) { setError(toUserMessage(e)); }
  }
  return (
    <div>
      <h2>Inviter un membre</h2>
      <form onSubmit={submit} noValidate className="card">
        <label>Email<input type="email" value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        <label>Rôle<select value={role} onChange={(e) => setRole(e.target.value as Role)}>
          <option value="MEMBER">MEMBER</option>{org.role === "OWNER" && <option value="ADMIN">ADMIN</option>}</select></label>
        <ErrorBox message={error} /><SuccessBox message={ok} />
        {link && <input readOnly value={link} aria-label="Lien d'invitation" onFocus={(e) => e.currentTarget.select()} />}
        <button disabled={busy}>{busy ? "Création…" : "Créer l'invitation"}</button>
      </form>
      <h2>Invitations</h2>
      <ErrorBox message={errorMessage} />
      {loading ? <Loading /> : !data || data.length === 0 ? <Empty>Aucune invitation.</Empty> : (
        <table><thead><tr><th>Email</th><th>Rôle</th><th>Statut</th><th>Expire</th><th></th></tr></thead><tbody>
          {data.map((i) => (
            <tr key={i.id}><td>{i.email}</td><td>{i.role}</td><td>{i.status}</td><td>{new Date(i.expires_at).toLocaleDateString("fr-FR")}</td>
              <td>{i.status === "PENDING" && (org.role === "OWNER" || i.role === "MEMBER") && <ConfirmButton label="Révoquer" onConfirm={() => revoke(i.id)} />}</td></tr>))}
        </tbody></table>)}
    </div>
  );
}
