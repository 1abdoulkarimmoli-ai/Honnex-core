import { useState } from "react";
import { useNavigate, useOutletContext } from "react-router-dom";
import { api, type Role } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { useAuth } from "../features/AuthContext";
import { toUserMessage } from "../lib/errors";
import { roleLabel } from "../lib/roles";
import { ConfirmButton, Empty, ErrorBox, Loading, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

export function MembersPage() {
  const { org, access } = useOutletContext<OrgContext>();
  const { user } = useAuth();
  const navigate = useNavigate();
  const isFounder = access.is_founder;
  const isAdmin = org.role === "ADMIN";
  const canSeePositions = isFounder || access.permissions.includes("employees.view");
  const members = useAsync(() => api.listMembers(org.id), [org.id]);
  const positions = useAsync(() => (canSeePositions ? api.listMemberPositions(org.id) : Promise.resolve([])), [org.id, canSeePositions]);
  const roles = useAsync(() => (isFounder ? api.listRoles(org.id) : Promise.resolve([])), [org.id, isFounder]);
  const [error, setError] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);

  async function act(fn: () => Promise<unknown>, success: string) {
    setError(null); setOk(null);
    try { await fn(); setOk(success); await members.reload(); await positions.reload(); } catch (e) { setError(toUserMessage(e)); }
  }
  async function leave() {
    setError(null);
    try { await api.leaveOrganization(org.id); navigate("/"); } catch (e) { setError(toUserMessage(e)); }
  }
  if (members.loading && !members.data) return <Loading />;
  const assignable = (roles.data ?? []).filter((r) => r.code !== "FOUNDER");
  return (
    <div>
      <h2>Membres</h2>
      <ErrorBox message={members.errorMessage ?? error} /><SuccessBox message={ok} />
      {!members.data || members.data.length === 0 ? <Empty>Aucun membre.</Empty> : (
        <ul className="list">
          {members.data.map((m) => {
            const self = m.user_id === user?.id;
            const pos = positions.data?.find((p) => p.user_id === m.user_id);
            const isOwnerRow = m.role === "OWNER";
            const canRemove = !self && (isFounder || (isAdmin && m.role === "MEMBER"));
            return (
              <li key={m.user_id} className="row">
                <div className="row-info">
                  <strong>{m.full_name ?? "—"}{self && " (vous)"}</strong>
                  {m.email && <span className="muted">{m.email}</span>}
                </div>
                <div className="row-actions">
                  {isFounder && !isOwnerRow && assignable.length > 0 ? (
                    <select value={pos?.role_id ?? ""} aria-label={`Poste de ${m.full_name ?? m.user_id}`}
                      onChange={(e) => {
                        const target = assignable.find((r) => r.id === e.target.value);
                        if (!target) return;
                        const loc = target.code === "DIRECTOR" ? null : pos?.location_id ?? null;
                        void act(() => api.assignMemberRole(org.id, m.user_id, target.id, loc), "Poste mis à jour.");
                      }}>
                      {!pos && <option value="">—</option>}
                      {assignable.map((r) => <option key={r.id} value={r.id}>{r.name}</option>)}
                    </select>
                  ) : (
                    <span className="badge">{pos?.role_name ?? roleLabel(m.role)}</span>
                  )}
                  {isFounder && !isOwnerRow && (
                    <select value={m.role} aria-label={`Droits historiques de ${m.full_name ?? m.user_id}`}
                      onChange={(e) => void act(() => api.changeRole(org.id, m.user_id, e.target.value as Role), "Droits mis à jour.")}>
                      <option value="ADMIN">Droits d'administration</option>
                      <option value="MEMBER">Droits de membre</option>
                    </select>
                  )}
                  {canRemove && <ConfirmButton label="Retirer" onConfirm={() => act(() => api.removeMember(org.id, m.user_id), "Membre retiré.")} />}
                </div>
              </li>
            );
          })}
        </ul>
      )}
      <h3>Quitter l'organisation</h3>
      <p className="muted">Le fondateur doit d'abord transférer la propriété avant de pouvoir quitter l'organisation.</p>
      <ConfirmButton label="Quitter" confirmLabel="Oui, quitter" onConfirm={leave} />
    </div>
  );
}
