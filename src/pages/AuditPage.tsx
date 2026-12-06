import { useEffect, useState } from "react";
import { useOutletContext } from "react-router-dom";
import { api, type AuditEntry } from "../lib/api";
import { toUserMessage } from "../lib/errors";
import { Empty, ErrorBox, Loading } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

const LABELS: Record<string, string> = {
  "organization.created": "Organisation créée", "organization.updated": "Organisation modifiée",
  "organization.profile_updated": "Profil de l'entreprise modifié", "organization.verification_submitted": "Vérification demandée",
  "organization.verification_changed": "Décision de vérification", "organization.archived": "Organisation archivée", "organization.restored": "Organisation restaurée",
  "invitation.created": "Invitation envoyée", "invitation.accepted": "Invitation acceptée", "invitation.declined": "Invitation refusée", "invitation.revoked": "Invitation révoquée",
  "member.added": "Membre ajouté", "member.role_changed": "Droits de base modifiés", "member.position_changed": "Poste modifié",
  "member.permission_changed": "Permission modifiée", "member.removed": "Membre retiré", "member.left": "Membre parti",
  "location.created": "Établissement créé", "location.updated": "Établissement modifié", "location.deactivated": "Établissement désactivé",
  "ownership.transfer_proposed": "Transfert de propriété proposé", "ownership.transfer_responded": "Réponse au transfert",
  "ownership.transfer_cancelled": "Transfert annulé", "ownership.transferred": "Propriété transférée",
};

function change(entry: AuditEntry): string | null {
  const o = entry.old_values; const n = entry.new_values;
  if (!o || !n) return null;
  return Object.keys(n).filter((k) => String(o[k]) !== String(n[k])).map((k) => `${k} : ${String(o[k] ?? "—")} → ${String(n[k] ?? "—")}`).join(" · ") || null;
}

export function AuditPage() {
  const { org } = useOutletContext<OrgContext>();
  const [items, setItems] = useState<AuditEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [more, setMore] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function load(before: string | null) {
    setLoading(true); setError(null);
    try {
      const rows = await api.listAuditEvents(org.id, 50, before);
      setItems((prev) => (before ? [...prev, ...rows] : rows));
      setMore(rows.length === 50);
    } catch (e) { setError(toUserMessage(e)); } finally { setLoading(false); }
  }
  useEffect(() => { void load(null); // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [org.id]);

  return (
    <div>
      <h2>Journal d'activité</h2>
      <ErrorBox message={error} />
      {loading && items.length === 0 ? <Loading /> : items.length === 0 ? <Empty>Aucun événement.</Empty> : (
        <ul className="list">
          {items.map((e) => (
            <li key={e.id}>
              <strong>{LABELS[e.event_type] ?? e.event_type}</strong>{e.actor_name ? ` · ${e.actor_name}` : ""}
              <span className="muted"> · {new Date(e.created_at).toLocaleString("fr-FR")}</span>
              {change(e) && <div className="muted">{change(e)}</div>}
            </li>
          ))}
        </ul>
      )}
      {more && <p><button type="button" disabled={loading} onClick={() => void load(items[items.length - 1]?.created_at ?? null)}>Voir plus</button></p>}
    </div>
  );
}
