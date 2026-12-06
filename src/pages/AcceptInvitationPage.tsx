import { useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { api } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { ErrorBox, Loading, SuccessBox } from "../components/ui";

function readToken(): string {
  const params = new URLSearchParams(window.location.hash.replace(/^#/, ""));
  return params.get("token") ?? "";
}

export function AcceptInvitationPage() {
  const navigate = useNavigate();
  const token = readToken();
  const { data, loading, errorMessage } = useAsync(
    () => (token ? api.previewInvitation(token) : Promise.resolve(null)),
    [token],
  );
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [ok, setOk] = useState<string | null>(null);

  if (!token) return <main className="card narrow"><h1>Invitation</h1><ErrorBox message="Lien d'invitation incomplet." /><p><Link to="/">Retour</Link></p></main>;
  if (loading) return <main className="card narrow"><Loading label="Vérification de l'invitation…" /></main>;
  if (errorMessage) return <main className="card narrow"><h1>Invitation</h1><ErrorBox message={errorMessage} /><p><Link to="/">Retour</Link></p></main>;
  if (!data || !data.ok) {
    return (
      <main className="card narrow"><h1>Invitation</h1>
        <ErrorBox message={toUserMessage({ message: data?.error ?? "invitation_invalid" })} />
        <p><Link to="/">Retour</Link></p>
      </main>
    );
  }

  async function accept() {
    setBusy(true); setError(null);
    try {
      const res = await api.acceptInvitationV2(token);
      if (!res.ok || !res.organization_id) { setError(toUserMessage({ message: res.error ?? "invitation_invalid" })); setBusy(false); return; }
      window.history.replaceState(null, "", "/invitation");
      navigate(`/organisations/${res.organization_id}`, { replace: true });
    } catch (e) { setError(toUserMessage(e)); setBusy(false); }
  }
  async function decline() {
    setBusy(true); setError(null);
    try { await api.declineInvitation(token); window.history.replaceState(null, "", "/invitation"); setOk("Invitation refusée."); }
    catch (e) { setError(toUserMessage(e)); } finally { setBusy(false); }
  }

  const perms = data.permissions ?? [];
  return (
    <main className="card narrow"><h1>Invitation</h1>
      <dl>
        <dt>Entreprise</dt><dd><strong>{data.organization_name}</strong></dd>
        <dt>Invité par</dt><dd>{data.inviter_name ?? "—"}</dd>
        <dt>Poste proposé</dt><dd>{data.position_name}</dd>
        {data.location_name && (<><dt>Établissement</dt><dd>{data.location_name}</dd></>)}
        <dt>Autorisations supplémentaires</dt><dd>{perms.length === 0 ? "Aucune" : perms.join(", ")}</dd>
        {data.expires_at && (<><dt>Expire le</dt><dd>{new Date(data.expires_at).toLocaleDateString("fr-FR")}</dd></>)}
      </dl>
      <ErrorBox message={error} /><SuccessBox message={ok} />
      {!ok && <p className="inline"><button disabled={busy} onClick={() => void accept()}>Accepter</button><button disabled={busy} onClick={() => void decline()}>Refuser</button></p>}
      <p><Link to="/">Retour</Link></p>
    </main>
  );
}
