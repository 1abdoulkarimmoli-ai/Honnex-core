import { useOutletContext } from "react-router-dom";
import { api } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { Empty, ErrorBox, Loading } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

const LABELS: Record<string, string> = {
  "organization.created": "Organisation créée", "organization.updated": "Organisation modifiée",
  "invitation.created": "Invitation envoyée", "invitation.accepted": "Invitation acceptée",
  "invitation.declined": "Invitation refusée", "invitation.revoked": "Invitation révoquée",
  "member.added": "Membre ajouté", "member.role_changed": "Rôle modifié",
  "member.removed": "Membre retiré", "member.left": "Membre parti",
};

export function OrgDashboard() {
  const { org } = useOutletContext<OrgContext>();
  const admin = org.role === "OWNER" || org.role === "ADMIN";
  const { data, loading, errorMessage } = useAsync(() => (admin ? api.listAudit(org.id) : Promise.resolve([])), [org.id, admin]);
  return (
    <div>
      <p className="muted">Identifiant : {org.slug} · Créée le {new Date(org.created_at).toLocaleDateString("fr-FR")}</p>
      <h2>Événements importants</h2>
      {!admin ? <Empty>Le journal des événements est réservé aux propriétaires et administrateurs.</Empty> : loading ? <Loading /> : (
        <>
          <ErrorBox message={errorMessage} />
          {!data || data.length === 0 ? <Empty>Aucun événement.</Empty> : (
            <ul className="list">{data.map((e) => (
              <li key={e.id}>{LABELS[e.event_type] ?? e.event_type} <span className="muted">· {new Date(e.created_at).toLocaleString("fr-FR")}</span></li>))}</ul>)}
        </>)}
    </div>
  );
}
