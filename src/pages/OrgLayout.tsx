import { NavLink, Outlet, useParams } from "react-router-dom";
import { api, type OrgSummary } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { Denied, ErrorBox, Loading } from "../components/ui";

export interface OrgContext { org: OrgSummary; reloadOrg: () => Promise<void> }

export function OrgLayout() {
  const { orgId = "" } = useParams();
  const { data, loading, errorMessage, reload } = useAsync(() => api.listMyOrganizations(), [orgId]);
  if (loading && !data) return <Loading />;
  if (errorMessage) return <ErrorBox message={errorMessage} />;
  const org = data?.find((o) => o.id === orgId);
  if (!org) return <Denied />;
  const admin = org.role === "OWNER" || org.role === "ADMIN";
  const ctx: OrgContext = { org, reloadOrg: reload };
  return (
    <section>
      <h1>{org.name} <span className="badge">{org.role}</span></h1>
      <nav className="tabs">
        <NavLink end to={`/organisations/${org.id}`}>Tableau de bord</NavLink>
        <NavLink to={`/organisations/${org.id}/membres`}>Membres</NavLink>
        {admin && <NavLink to={`/organisations/${org.id}/invitations`}>Invitations</NavLink>}
        <NavLink to={`/organisations/${org.id}/parametres`}>Paramètres</NavLink>
      </nav>
      <Outlet context={ctx} />
    </section>
  );
}
