import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { api } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { extractInvitationToken, orgNameError } from "../lib/validation";
import { roleLabel } from "../lib/roles";
import { hasCode } from "../lib/errors";
import { ReauthBox } from "../components/Reauth";
import { Empty, ErrorBox, Loading, SuccessBox } from "../components/ui";

export function OrganizationsPage() {
  const navigate = useNavigate();
  const { data, loading, errorMessage } = useAsync(() => api.listMyOrganizations(), []);
  const [link, setLink] = useState("");
  const [joinError, setJoinError] = useState<string | null>(null);
  const archived = useAsync(() => api.listArchivedOrganizations(), []);
  const [restoreError, setRestoreError] = useState<string | null>(null);
  const [restoreOk, setRestoreOk] = useState<string | null>(null);
  const [needReauth, setNeedReauth] = useState(false);

  async function restore(id: string) {
    setRestoreError(null); setRestoreOk(null);
    try {
      await api.restoreOrganization(id); setRestoreOk("Organisation restaurée.");
      await archived.reload(); navigate(`/organisations/${id}`);
    } catch (e) { if (hasCode(e, "recent_login_required")) setNeedReauth(true); setRestoreError(toUserMessage(e)); }
  }

  function join(e: FormEvent) {
    e.preventDefault();
    setJoinError(null);
    const token = extractInvitationToken(link);
    if (!token) return setJoinError("Lien d'invitation invalide. Collez le lien complet que vous avez reçu.");
    // L'aperçu (entreprise, poste, établissement…) s'affiche avant toute acceptation.
    navigate({ pathname: "/invitation", hash: `#token=${token}` });
  }

  return (
    <section>
      <h1>Mes organisations</h1>
      <ErrorBox message={errorMessage} />
      {loading ? <Loading /> : !data || data.length === 0 ? (
        <Empty>Vous n'appartenez à aucune organisation. Créez la vôtre ou rejoignez-en une avec un lien d'invitation.</Empty>
      ) : (
        <ul className="list">
          {data.map((o) => (
            <li key={o.id}><span className="badge">{roleLabel(o.role)}</span> <Link to={`/organisations/${o.id}`}>{o.name}</Link></li>
          ))}
        </ul>
      )}
      <p><Link className="button" to="/organisations/nouvelle">Créer une organisation</Link></p>

      {archived.data && archived.data.length > 0 && (
        <div className="card">
          <h2>Organisations archivées</h2>
          <ErrorBox message={restoreError} /><SuccessBox message={restoreOk} />
          {needReauth && <ReauthBox onDone={() => { setNeedReauth(false); setRestoreError(null); setRestoreOk("Identité confirmée : relancez la restauration."); }} />}
          <ul className="list">
            {archived.data.map((a) => (
              <li key={a.id} className="row">
                <div className="row-info"><strong>{a.name}</strong><span className="muted">Restauration possible encore {a.days_left} jour{a.days_left > 1 ? "s" : ""}</span></div>
                <div className="row-actions"><button type="button" onClick={() => void restore(a.id)}>Restaurer</button></div>
              </li>
            ))}
          </ul>
        </div>
      )}

      <form onSubmit={join} noValidate className="card">
        <h2>Rejoindre avec un lien</h2>
        <label>Lien d'invitation<input value={link} placeholder="Collez ici le lien reçu" onChange={(e) => setLink(e.target.value)} /></label>
        <ErrorBox message={joinError} />
        <button>Voir l'invitation</button>
      </form>
    </section>
  );
}

export function NewOrganizationPage() {
  const navigate = useNavigate();
  const [name, setName] = useState(""); const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null);
  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    const nameError = orgNameError(name);
    if (nameError) return setError(nameError);
    setBusy(true);
    try { const org = await api.createOrganization(name.trim()); navigate(`/organisations/${org.id}`); }
    catch (err) { setError(toUserMessage(err)); setBusy(false); }
  }
  return (
    <section className="card narrow"><h1>Nouvelle organisation</h1>
      <form onSubmit={submit} noValidate>
        <label>Nom de l'organisation<input value={name} onChange={(e) => setName(e.target.value)} /></label>
        <ErrorBox message={error} /><button disabled={busy}>{busy ? "Création…" : "Créer"}</button>
      </form>
      <p><Link to="/">Retour</Link></p>
    </section>
  );
}
