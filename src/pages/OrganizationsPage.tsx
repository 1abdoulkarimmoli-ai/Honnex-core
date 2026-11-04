import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { api } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { isValidOrgName } from "../lib/validation";
import { Empty, ErrorBox, Loading } from "../components/ui";

export function OrganizationsPage() {
  const { data, loading, errorMessage } = useAsync(() => api.listMyOrganizations(), []);
  return (
    <section><h1>Mes organisations</h1>
      <ErrorBox message={errorMessage} />
      {loading ? <Loading /> : !data || data.length === 0 ? <Empty>Vous n'appartenez à aucune organisation. <Link to="/organisations/nouvelle">Créez la première.</Link></Empty> : (
        <ul className="list">{data.map((o) => (
          <li key={o.id}><Link to={`/organisations/${o.id}`}>{o.name}</Link> <span className="badge">{o.role}</span></li>))}</ul>)}
      <p><Link className="button" to="/organisations/nouvelle">Nouvelle organisation</Link></p>
    </section>
  );
}

export function NewOrganizationPage() {
  const navigate = useNavigate();
  const [name, setName] = useState(""); const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null);
  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    if (!isValidOrgName(name)) return setError("Le nom doit contenir entre 2 et 100 caractères.");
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
    </section>
  );
}
