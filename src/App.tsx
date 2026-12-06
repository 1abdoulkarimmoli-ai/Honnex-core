import { BrowserRouter, Link, Navigate, Route, Routes } from "react-router-dom";
import { AuthProvider, useAuth } from "./features/AuthContext";
import { RequireAuth } from "./components/ui";
import { ForgotPasswordPage, LoginPage, ResetPasswordPage, SignupPage } from "./pages/AuthPages";
import { ProfilePage } from "./pages/ProfilePage";
import { NewOrganizationPage, OrganizationsPage } from "./pages/OrganizationsPage";
import { OrgLayout } from "./pages/OrgLayout";
import { OrgDashboard } from "./pages/OrgDashboard";
import { MembersPage } from "./pages/MembersPage";
import { InvitationsPage } from "./pages/InvitationsPage";
import { SettingsPage } from "./pages/SettingsPage";
import { AcceptInvitationPage } from "./pages/AcceptInvitationPage";
import { LocationsPage } from "./pages/LocationsPage";
import { CompanyPage } from "./pages/CompanyPage";
import { AuditPage } from "./pages/AuditPage";

function Header() {
  const { session, signOut } = useAuth();
  return (
    <header className="topbar"><Link to="/" className="brand">HOMNEX</Link>
      {session && <nav><Link to="/">Organisations</Link><Link to="/profil">Profil</Link><button onClick={() => void signOut()}>Se déconnecter</button></nav>}
    </header>
  );
}

export function App() {
  return (
    <BrowserRouter>
      <AuthProvider>
        <Header />
        <div className="container">
          <Routes>
            <Route path="/connexion" element={<LoginPage />} />
            <Route path="/inscription" element={<SignupPage />} />
            <Route path="/mot-de-passe-oublie" element={<ForgotPasswordPage />} />
            <Route path="/nouveau-mot-de-passe" element={<ResetPasswordPage />} />
            <Route path="/invitation" element={<RequireAuth><AcceptInvitationPage /></RequireAuth>} />
            <Route path="/" element={<RequireAuth><OrganizationsPage /></RequireAuth>} />
            <Route path="/profil" element={<RequireAuth><ProfilePage /></RequireAuth>} />
            <Route path="/organisations/nouvelle" element={<RequireAuth><NewOrganizationPage /></RequireAuth>} />
            <Route path="/organisations/:orgId" element={<RequireAuth><OrgLayout /></RequireAuth>}>
              <Route index element={<OrgDashboard />} />
              <Route path="membres" element={<MembersPage />} />
              <Route path="invitations" element={<InvitationsPage />} />
              <Route path="etablissements" element={<LocationsPage />} />
              <Route path="entreprise" element={<CompanyPage />} />
              <Route path="journal" element={<AuditPage />} />
              <Route path="parametres" element={<SettingsPage />} />
            </Route>
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </div>
      </AuthProvider>
    </BrowserRouter>
  );
}
