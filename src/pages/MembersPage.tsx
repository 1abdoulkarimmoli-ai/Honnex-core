import { useState } from "react";
import { useNavigate, useOutletContext } from "react-router-dom";
import { api, type Role } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { useAuth } from "../features/AuthContext";
import { toUserMessage } from "../lib/errors";
import { ConfirmButton, Empty, ErrorBox, Loading, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

export function MembersPage() {
  const { org } = useOutletContext<OrgContext>();
  const { user } = useAuth();
  const navigate = useNavigate();
  const { data, loading, errorMessage, reload } = useAsync(() => api.listMembers(org.id), [org.id]);
  const [error, setError] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);
  const isOwner = org.role === "OWNER"; const isAdmin = org.role === "ADMIN";

  async function act(fn: () => Promise<unknown>, success: string) {
    setError(null); setOk(null);
    try { await fn(); setOk(success); await reload(); } catch (e) { setError(toUserMessage(e)); }
  }
  async function leave() {
    setError(null);
    try { await api.leaveOrganization(org.id); navigate("/"); } catch (e) { setError(toUserMessage(e)); }
  }
  if (loading) return <Loading />;
  return (
    <div>
      <h2>Membres</h2>
      <ErrorBox message={errorMessage ?? error} /><SuccessBox message={ok} />
      {!data || data.length === 0 ? <Empty>Aucun membre.</Empty> : (
        <table><thead><tr><th>Nom</th><th>Email</th><th>Rôle</th><th></th></tr></thead><tbody>
          {data.map((m) => {
            const self = m.user_id === user?.id;
            const canRemove = !self && (isOwner || (isAdmin && m.role === "MEMBER"));
            return (
              <tr key={m.user_id}>
                <td>{m.full_name ?? "—"}{self && " (vous)"}</td><td>{m.email ?? "—"}</td>
                <td>{isOwner ? (
                  <select value={m.role} aria-label={`Rôle de ${m.full_name ?? m.user_id}`}
                    onChange={(e) => void act(() => api.changeRole(org.id, m.user_id, e.target.value as Role), "Rôle mis à jour.")}>
                    <option value="OWNER">OWNER</option><option value="ADMIN">ADMIN</option><option value="MEMBER">MEMBER</option>
                  </select>) : m.role}</td>
                <td>{canRemove && <ConfirmButton label="Retirer" onConfirm={() => act(() => api.removeMember(org.id, m.user_id), "Membre retiré.")} />}</td>
              </tr>);
          })}
        </tbody></table>)}
      <h3>Quitter l'organisation</h3>
      <ConfirmButton label="Quitter" confirmLabel="Oui, quitter" onConfirm={leave} />
    </div>
  );
}
