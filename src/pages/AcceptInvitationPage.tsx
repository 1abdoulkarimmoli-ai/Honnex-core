import { useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { api } from "../lib/api";
import { toUserMessage } from "../lib/errors";
import { ErrorBox, SuccessBox } from "../components/ui";

function readToken(): string {
  const params = new URLSearchParams(window.location.hash.replace(/^#/, ""));
  return params.get("token") ?? "";
}

export function AcceptInvitationPage() {
  const navigate = useNavigate();
  const token = readToken();
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);
  if (!token) return <main className="card narrow"><h1>Invitation</h1><ErrorBox message="Lien d'invitation incomplet." /></main>;
  async function accept() {
    setBusy(true); setError(null);
    try { const r = await api.acceptInvitation(token); window.history.replaceState(null, "", "/invitation"); navigate(`/organisations/${r[0].organization_id}`, { replace: true }); }
    catch (e) { setError(toUserMessage(e)); setBusy(false); }
  }
  async function decline() {
    setBusy(true); setError(null);
    try { await api.declineInvitation(token); window.history.replaceState(null, "", "/invitation"); setOk("Invitation refusée."); }
    catch (e) { setError(toUserMessage(e)); } finally { setBusy(false); }
  }
  return (
    <main className="card narrow"><h1>Invitation à rejoindre une organisation</h1>
      <p>Vous devez être connecté avec l'adresse email qui a reçu l'invitation.</p>
      <ErrorBox message={error} /><SuccessBox message={ok} />
      {!ok && <p className="inline"><button disabled={busy} onClick={() => void accept()}>Accepter</button><button disabled={busy} onClick={() => void decline()}>Refuser</button></p>}
      <p><Link to="/">Retour</Link></p>
    </main>
  );
}
