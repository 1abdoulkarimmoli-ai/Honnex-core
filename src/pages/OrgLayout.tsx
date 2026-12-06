import { NavLink, Outlet, useParams } from "react-router-dom";
import { api, type Access, type OrgSummary } from "../lib/api";
import { useAsync } from "../lib/useAsync";
import { roleLabel } from "../lib/roles";
import { Denied, ErrorBox, Loading } from "../components/ui";

export interface OrgContext { org: OrgSummary; access: Access; reloadOrg: () => Promise<void> }

export function OrgLayout() {
  const { orgId = "" } = useParams();
  const { data, loading, errorMessage, reload } = useAsync(async () => {
    const orgs = await api.listMyOrganizations();
    const org = orgs.find((o) => o.id === orgId) ?? null;
    if (!org) return { org: null, access: null };
    const access = await api.getMyAccess(orgId);
    return { org, access };
  }, [orgId]);

  if (loading && !data) return <Loading />;
  if (errorMessage) return <ErrorBox message={errorMessage} />;
  if (!data || !data.org || !data.access) return <Denied />;
  const { org, access } = data;
  const canInvite = access.is_founder || access.permissions.includes("employees.invite") || org.role === "OWNER" || org.role === "ADMIN";
  const canLocations = access.is_founder || access.permissions.includes("locations.view");
  const canCompany = access.is_founder || access.can_view_all || access.permissions.includes("organization.settings.update");
  const canAudit = access.is_founder || access.permissions.includes("audit.view") || org.role === "OWNER" || org.role === "ADMIN";
  const ctx: OrgContext = { org, access, reloadOrg: reload };
  return (
    <section>
      <h1><span className="badge">{access.position_name ?? roleLabel(org.role)}</span> {org.name}</h1>
      <nav className="tabs">
        <NavLink end to={`/organisations/${org.id}`}>Tableau de bord</NavLink>
        <NavLink to={`/organisations/${org.id}/membres`}>Membres</NavLink>
        {canInvite && <NavLink to={`/organisations/${org.id}/invitations`}>Invitations</NavLink>}
        {canLocations && <NavLink to={`/organisations/${org.id}/etablissements`}>Établissements</NavLink>}
        {canCompany && <NavLink to={`/organisations/${org.id}/entreprise`}>Entreprise</NavLink>}
        {canAudit && <NavLink to={`/organisations/${org.id}/journal`}>Journal</NavLink>}
        <NavLink to={`/organisations/${org.id}/parametres`}>Paramètres</NavLink>
      </nav>
      <Outlet context={ctx} />
    </section>
  );
}
