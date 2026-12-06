import { supabase } from "./supabase";
import { appBaseUrl } from "./appUrl";

export type Role = "OWNER" | "ADMIN" | "MEMBER";
export interface OrgSummary { id: string; name: string; slug: string; role: Role; created_at: string }
export interface Member { user_id: string; role: Role; full_name: string | null; email: string | null; joined_at: string }
export interface Invitation {
  id: string; email: string; role: Role; status: string; expires_at: string; created_at: string; responded_at: string | null;
  position_code?: string | null; position_name?: string | null; location_id?: string | null; location_name?: string | null; permissions_count?: number;
}
export interface Access {
  base_role: Role; is_founder: boolean; can_view_all: boolean; position_code: string | null; position_name: string | null;
  location_id: string | null; permissions: string[];
}
export interface RoleInfo { id: string; code: string | null; name: string; description: string | null; is_system: boolean; permission_count: number }
export interface MemberPosition { user_id: string; role_id: string; role_code: string | null; role_name: string; location_id: string | null }
export interface LocationInfo { id: string; name: string; kind: string; city: string | null; address: string | null; is_active: boolean }
export interface InvitationPreview {
  ok: boolean; error?: string; organization_name?: string; inviter_name?: string | null; position_name?: string;
  location_name?: string | null; base_role?: Role; permissions?: string[]; expires_at?: string;
}
export interface AcceptResult { ok: boolean; error?: string; organization_id?: string; role?: Role; position_code?: string | null; position_name?: string | null }
export interface OrgProfile {
  legal_name?: string | null; trade_name?: string | null; logo_url?: string | null; sector?: string | null; business_type?: string | null;
  country?: string; city?: string | null; address?: string | null; phone?: string | null; email?: string | null; website?: string | null;
  description?: string | null; currency?: string; registration_type?: string | null; registration_number?: string | null;
  verification_status?: string; is_verified: boolean;
}
export interface VerificationStatus { status: string; case_id?: string; submitted_at?: string; reviewed_at?: string | null; note?: string | null }
export interface OwnershipTransfer { status: string; transfer_id?: string; expires_at?: string; is_target?: boolean }
export interface ArchivedOrg { id: string; name: string; archived_at: string; days_left: number }
export interface AuditEntry {
  id: string; event_type: string; actor_id: string | null; actor_name: string | null; target_user_id: string | null;
  resource_type: string | null; resource_id: string | null; old_values: Record<string, unknown> | null;
  new_values: Record<string, unknown> | null; justification: string | null; result: string; metadata: Record<string, unknown>; created_at: string;
}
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
  getMyAccess: (orgId: string) => rpc<Access>("get_my_access", { p_org: orgId }),
  listRoles: (orgId: string) => rpc<RoleInfo[]>("list_roles", { p_org: orgId }),
  listMemberPositions: (orgId: string) => rpc<MemberPosition[]>("list_member_positions", { p_org: orgId }),
  listLocations: (orgId: string) => rpc<LocationInfo[]>("list_locations", { p_org: orgId }),
  assignMemberRole: (orgId: string, userId: string, roleId: string, locationId: string | null) =>
    rpc<void>("assign_member_role", { p_org: orgId, p_user: userId, p_role_id: roleId, p_location: locationId }),
  createPositionInvitation: (orgId: string, email: string, positionId: string, locationId: string | null, permissions: string[], days: number) =>
    rpc<{ invitation_id: string; invitation_token: string; invitation_expires_at: string }[]>("create_position_invitation",
      { p_org: orgId, p_email: email, p_position: positionId, p_location: locationId, p_permissions: permissions, p_days: days }),
  previewInvitation: (token: string) => rpc<InvitationPreview>("preview_invitation", { p_token: token }),
  acceptInvitationV2: (token: string) => rpc<AcceptResult>("accept_invitation_v2", { p_token: token }),
  createLocation: (orgId: string, name: string, kind: string, city: string | null, address: string | null) =>
    rpc<LocationInfo>("create_location", { p_org: orgId, p_name: name, p_kind: kind, p_city: city, p_address: address }),
  setLocationActive: (orgId: string, locationId: string, active: boolean) =>
    rpc<void>("set_location_active", { p_org: orgId, p_location: locationId, p_active: active }),
  getOrganizationProfile: (orgId: string) => rpc<OrgProfile>("get_organization_profile", { p_org: orgId }),
  updateOrganizationProfile: (orgId: string, data: Record<string, string | null>) =>
    rpc<void>("update_organization_profile", { p_org: orgId, p_data: data }),
  getVerificationStatus: (orgId: string) => rpc<VerificationStatus>("get_verification_status", { p_org: orgId }),
  submitVerification: (orgId: string) => rpc<string>("submit_verification", { p_org: orgId, p_document_path: null }),
  getOwnershipTransfer: (orgId: string) => rpc<OwnershipTransfer>("get_ownership_transfer", { p_org: orgId }),
  proposeOwnershipTransfer: (orgId: string, toUser: string, confirm: string) =>
    rpc<string>("propose_ownership_transfer", { p_org: orgId, p_to: toUser, p_confirm: confirm }),
  respondOwnershipTransfer: (transferId: string, accept: boolean) =>
    rpc<void>("respond_ownership_transfer", { p_transfer: transferId, p_accept: accept }),
  cancelOwnershipTransfer: (transferId: string) => rpc<void>("cancel_ownership_transfer", { p_transfer: transferId }),
  completeOwnershipTransfer: (transferId: string, confirm: string) =>
    rpc<void>("complete_ownership_transfer", { p_transfer: transferId, p_confirm: confirm }),
  archiveOrganization: (orgId: string, confirm: string) => rpc<void>("archive_organization", { p_org: orgId, p_confirm: confirm }),
  restoreOrganization: (orgId: string) => rpc<void>("restore_organization", { p_org: orgId }),
  listArchivedOrganizations: () => rpc<ArchivedOrg[]>("list_archived_organizations"),
  listAuditEvents: (orgId: string, limit: number, before: string | null) =>
    rpc<AuditEntry[]>("list_audit_events", { p_org: orgId, p_limit: limit, p_before: before }),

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
  return `${appBaseUrl()}/invitation#token=${encodeURIComponent(token)}`;
}
