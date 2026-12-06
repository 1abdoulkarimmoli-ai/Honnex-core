import { useState } from "react";
import { useNavigate, useOutletContext } from "react-router-dom";
import { api } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { hasCode, toUserMessage } from "../lib/errors";
import { useAuth } from "../features/AuthContext";
import { ReauthBox } from "../components/Reauth";
import { ErrorBox, SuccessBox } from "../components/ui";
import type { OrgContext } from "./OrgLayout";

export function OwnershipSection() {
  const { org, access, reloadOrg } = useOutletContext<OrgContext>();
  const { user } = useAuth();
  const transfer = useAsync(() => api.getOwnershipTransfer(org.id), [org.id]);
  const members = useAsync(() => (access.is_founder ? api.listMembers(org.id) : Promise.resolve([])), [org.id, access.is_founder]);
  const [target, setTarget] = useState("");
  const [confirm, setConfirm] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [ok, setOk] = useState<string | null>(null);
  const [needReauth, setNeedReauth] = useState(false);

  const t = transfer.data;
  if (transfer.error || !t) return null; // ni fondateur ni destinataire : rien à afficher
  const candidates = (members.data ?? []).filter((m) => m.user_id !== user?.id && m.role !== "OWNER");

  async function run(fn: () => Promise<unknown>, success: string) {
    setError(null); setOk(null);
    try { await fn(); setOk(success); setConfirm(""); setTarget(""); await transfer.reload(); await reloadOrg(); }
    catch (e) { if (hasCode(e, "recent_login_required")) setNeedReauth(true); setError(toUserMessage(e)); }
  }

  return (
    <div className="card">
      <h3>Propriété de l'organisation</h3>
      <ErrorBox message={error} /><SuccessBox message={ok} />
      {needReauth && <ReauthBox onDone={() => { setNeedReauth(false); setError(null); setOk("Identité confirmée : validez de nouveau l'action."); }} />}
      {t.status === "NONE" && access.is_founder && (
        <div>
          <p className="muted">Le transfert se fait en trois temps : vous proposez, la personne accepte, puis vous confirmez avec une connexion récente. Vous deviendrez administrateur.</p>
          <label>Nouveau propriétaire
            <select value={target} onChange={(e) => setTarget(e.target.value)}>
              <option value="">Choisir un membre</option>
              {candidates.map((m) => <option key={m.user_id} value={m.user_id}>{m.full_name ?? m.email ?? m.user_id}</option>)}
            </select>
          </label>
          <label>Tapez le nom exact de l'organisation pour confirmer<input value={confirm} onChange={(e) => setConfirm(e.target.value)} /></label>
          <button type="button" disabled={!target || !confirm} onClick={() => void run(() => api.proposeOwnershipTransfer(org.id, target, confirm), "Transfert proposé.")}>Proposer le transfert</button>
        </div>
      )}
      {t.status === "PENDING" && t.is_target && (
        <div>
          <p>Le propriétaire vous propose de devenir propriétaire de cette organisation.</p>
          <p className="inline">
            <button type="button" onClick={() => void run(() => api.respondOwnershipTransfer(t.transfer_id ?? "", true), "Vous avez accepté. Le propriétaire doit encore confirmer.")}>Accepter</button>
            <button type="button" onClick={() => void run(() => api.respondOwnershipTransfer(t.transfer_id ?? "", false), "Vous avez refusé.")}>Refuser</button>
          </p>
        </div>
      )}
      {t.status === "PENDING" && !t.is_target && (
        <div>
          <p>Transfert proposé : en attente de la réponse du destinataire.</p>
          <button type="button" className="danger" onClick={() => void run(() => api.cancelOwnershipTransfer(t.transfer_id ?? ""), "Transfert annulé.")}>Annuler le transfert</button>
        </div>
      )}
      {t.status === "ACCEPTED" && t.is_target && <p>Vous avez accepté : le propriétaire doit maintenant confirmer le transfert.</p>}
      {t.status === "ACCEPTED" && !t.is_target && (
        <div>
          <p>Le destinataire a accepté. Confirmez pour transférer définitivement la propriété (connexion récente exigée).</p>
          <label>Tapez le nom exact de l'organisation<input value={confirm} onChange={(e) => setConfirm(e.target.value)} /></label>
          <p className="inline">
            <button type="button" className="danger" disabled={!confirm} onClick={() => void run(() => api.completeOwnershipTransfer(t.transfer_id ?? "", confirm), "Propriété transférée.")}>Transférer la propriété</button>
            <button type="button" onClick={() => void run(() => api.cancelOwnershipTransfer(t.transfer_id ?? ""), "Transfert annulé.")}>Annuler</button>
          </p>
        </div>
      )}
      {t.status === "EXPIRED" && <p className="muted">Le dernier transfert a expiré. Vous pouvez en proposer un nouveau.</p>}
    </div>
  );
}

export function ArchiveSection() {
  const { org, access } = useOutletContext<OrgContext>();
  const navigate = useNavigate();
  const [confirm, setConfirm] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [needReauth, setNeedReauth] = useState(false);
  const [info, setInfo] = useState<string | null>(null);
  if (!access.is_founder) return null;

  async function archive() {
    setError(null); setInfo(null);
    try { await api.archiveOrganization(org.id, confirm); navigate("/", { replace: true }); }
    catch (e) { if (hasCode(e, "recent_login_required")) setNeedReauth(true); setError(toUserMessage(e)); }
  }
  return (
    <div className="card">
      <h3>Archiver l'organisation</h3>
      <p className="muted">L'organisation disparaît pour tous ses membres mais rien n'est effacé : vous pouvez la restaurer pendant 30 jours depuis « Mes organisations ».</p>
      <ErrorBox message={error} /><SuccessBox message={info} />
      {needReauth && <ReauthBox onDone={() => { setNeedReauth(false); setError(null); setInfo("Identité confirmée : validez de nouveau l'archivage."); }} />}
      <label>Tapez le nom exact de l'organisation pour confirmer<input value={confirm} onChange={(e) => setConfirm(e.target.value)} /></label>
      <button type="button" className="danger" disabled={!confirm} onClick={() => void archive()}>Archiver l'organisation</button>
    </div>
  );
}
