import { supabase } from "./supabase";

export type Role = "OWNER" | "ADMIN" | "MEMBER";
export interface OrgSummary { id: string; name: string; slug: string; role: Role; created_at: string }
export interface Member { user_id: string; role: Role; full_name: string | null; email: string | null; joined_at: string }
export interface Invitation { id: string; email: string; role: Role; status: string; expires_at: string; created_at: string; responded_at: string | null }
export interface AuditEvent { id: string; event_type: string; actor_id: string | null; target_user_id: string | null; metadata: Record<string, unknown>; created_at: string }
export interface Profile { id: string; full_name: string | null; email: string | null; phone: string | null; avatar_url: string | null }

async function rpc<T>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw error;
  return data as T;
}

export const api = {
  listMyOrganizations: () => rpc<OrgSummary[]>("list_my_organizations"),
  createOrganization: (name: string) => rpc<{ id: string; slug: string }>("create_organization", { p_name: name }),
  updateOrganization: (orgId: string, name: string) => rpc<{ id: string; name: string }>("update_organization", { p_org: orgId, p_name: name }),
  listMembers: (orgId: string) => rpc<Member[]>("list_organization_members", { p_org: orgId }),
  changeRole: (orgId: string, userId: string, role: Role) => rpc<void>("change_member_role", { p_org: orgId, p_user: userId, p_role: role }),
  removeMember: (orgId: string, userId: string) => rpc<void>("remove_member", { p_org: orgId, p_user: userId }),
  leaveOrganization: (orgId: string) => rpc<void>("leave_organization", { p_org: orgId }),
  listInvitations: (orgId: string) => rpc<Invitation[]>("list_invitations", { p_org: orgId }),
  createInvitation: (orgId: string, email: string, role: Role) =>
    rpc<{ invitation_id: string; invitation_token: string; invitation_expires_at: string }[]>("create_invitation", { p_org: orgId, p_email: email, p_role: role }),
  revokeInvitation: (id: string) => rpc<void>("revoke_invitation", { p_invitation: id }),
  acceptInvitation: (token: string) => rpc<{ organization_id: string; role: Role }[]>("accept_invitation", { p_token: token }),
  declineInvitation: (token: string) => rpc<void>("decline_invitation", { p_token: token }),

  async getProfile(userId: string): Promise<Profile | null> {
    const { data, error } = await supabase.from("profiles").select("id, full_name, email, phone, avatar_url").eq("id", userId).maybeSingle();
    if (error) throw error;
    return data as Profile | null;
  },
  async updateProfile(userId: string, patch: { full_name: string; phone: string | null }): Promise<void> {
    const { error } = await supabase.from("profiles").update(patch).eq("id", userId);
    if (error) throw error;
  },
  async listAudit(orgId: string): Promise<AuditEvent[]> {
    const { data, error } = await supabase
      .from("audit_events").select("id, event_type, actor_id, target_user_id, metadata, created_at")
      .eq("organization_id", orgId).order("created_at", { ascending: false }).limit(50);
    if (error) throw error;
    return (data ?? []) as AuditEvent[];
  },
};

export function invitationLink(token: string): string {
  // Le jeton est placé dans le fragment (#) : il n'est jamais envoyé au serveur ni aux journaux d'accès.
  return `${window.location.origin}/invitation#token=${encodeURIComponent(token)}`;
}
