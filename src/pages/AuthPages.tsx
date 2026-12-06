import { useState, type FormEvent } from "react";
import { Link, Navigate, useLocation, useNavigate } from "react-router-dom";
import { supabase } from "../lib/supabase";
import { appBaseUrl } from "../lib/appUrl";
import { isValidEmail, isValidFullName, isValidPassword, normalizeEmail } from "../lib/validation";
import { ErrorBox, Loading, SuccessBox } from "../components/ui";
import { useAuth } from "../features/AuthContext";

function authMessage(msg: string): string {
  const m = msg.toLowerCase();
  if (m.includes("invalid login")) return "Email ou mot de passe incorrect.";
  if (m.includes("email not confirmed")) return "Confirmez d'abord votre email (lien reçu par message).";
  if (m.includes("already registered")) return "Un compte existe déjà avec cet email.";
  if (m.includes("rate limit") || m.includes("too many")) return "Trop de tentatives. Patientez avant de réessayer.";
  return "Opération impossible. Vérifiez vos informations et réessayez.";
}

export function LoginPage() {
  const { session, loading } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const from = (location.state as { from?: string } | null)?.from ?? "/";
  const [email, setEmail] = useState(""); const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null);
  if (loading) return <Loading />;
  if (session) return <Navigate to={from} replace />;

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    if (!isValidEmail(email)) return setError("Adresse email invalide.");
    if (!password) return setError("Saisissez votre mot de passe.");
    setBusy(true);
    const { error: err } = await supabase.auth.signInWithPassword({ email: normalizeEmail(email), password });
    setBusy(false);
    if (err) return setError(authMessage(err.message));
    navigate(from, { replace: true });
  }
  return (
    <main className="card narrow"><h1>Connexion</h1>
      <form onSubmit={submit} noValidate>
        <label>Email<input type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        <label>Mot de passe<input type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} /></label>
        <ErrorBox message={error} />
        <button disabled={busy}>{busy ? "Connexion…" : "Se connecter"}</button>
      </form>
      <p><Link to="/mot-de-passe-oublie">Mot de passe oublié ?</Link> · <Link to="/inscription">Créer un compte</Link></p>
    </main>
  );
}

export function SignupPage() {
  const [fullName, setFullName] = useState(""); const [email, setEmail] = useState(""); const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null); const [done, setDone] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    if (!isValidFullName(fullName)) return setError("Saisissez votre nom complet.");
    if (!isValidEmail(email)) return setError("Adresse email invalide.");
    if (!isValidPassword(password)) return setError("Le mot de passe doit contenir entre 10 et 72 caractères.");
    setBusy(true);
    const { error: err } = await supabase.auth.signUp({
      email: normalizeEmail(email), password,
      options: { data: { full_name: fullName.trim() }, emailRedirectTo: `${appBaseUrl()}/connexion` },
    });
    setBusy(false);
    if (err) return setError(authMessage(err.message));
    setDone(true);
  }
  if (done) return <main className="card narrow"><h1>Compte créé</h1>
    <SuccessBox message="Si la confirmation d'email est activée, un lien vous a été envoyé. Confirmez-le puis connectez-vous." />
    <p><Link to="/connexion">Aller à la connexion</Link></p></main>;
  return (
    <main className="card narrow"><h1>Créer un compte</h1>
      <form onSubmit={submit} noValidate>
        <label>Nom complet<input autoComplete="name" value={fullName} onChange={(e) => setFullName(e.target.value)} /></label>
        <label>Email<input type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        <label>Mot de passe (10 à 72 caractères)<input type="password" autoComplete="new-password" value={password} onChange={(e) => setPassword(e.target.value)} /></label>
        <ErrorBox message={error} />
        <button disabled={busy}>{busy ? "Création…" : "Créer mon compte"}</button>
      </form>
      <p><Link to="/connexion">J'ai déjà un compte</Link></p>
    </main>
  );
}

export function ForgotPasswordPage() {
  const [email, setEmail] = useState(""); const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null); const [done, setDone] = useState(false);
  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    if (!isValidEmail(email)) return setError("Adresse email invalide.");
    setBusy(true);
    await supabase.auth.resetPasswordForEmail(normalizeEmail(email), { redirectTo: `${appBaseUrl()}/nouveau-mot-de-passe` });
    setBusy(false); setDone(true); // réponse identique que le compte existe ou non
  }
  return (
    <main className="card narrow"><h1>Mot de passe oublié</h1>
      {done ? <SuccessBox message="Si un compte existe pour cet email, un lien de réinitialisation vient d'être envoyé." /> : (
        <form onSubmit={submit} noValidate>
          <label>Email<input type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} /></label>
          <ErrorBox message={error} /><button disabled={busy}>{busy ? "Envoi…" : "Envoyer le lien"}</button>
        </form>)}
      <p><Link to="/connexion">Retour à la connexion</Link></p>
    </main>
  );
}

export function ResetPasswordPage() {
  const { session, loading } = useAuth();
  const navigate = useNavigate();
  const [password, setPassword] = useState(""); const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null);
  if (loading) return <Loading />;
  if (!session) return <main className="card narrow"><h1>Lien invalide</h1><ErrorBox message="Le lien de réinitialisation est invalide ou expiré." /><p><Link to="/mot-de-passe-oublie">Demander un nouveau lien</Link></p></main>;
  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    if (!isValidPassword(password)) return setError("Le mot de passe doit contenir entre 10 et 72 caractères.");
    setBusy(true);
    const { error: err } = await supabase.auth.updateUser({ password });
    setBusy(false);
    if (err) return setError(authMessage(err.message));
    navigate("/", { replace: true });
  }
  return (
    <main className="card narrow"><h1>Nouveau mot de passe</h1>
      <form onSubmit={submit} noValidate>
        <label>Nouveau mot de passe<input type="password" autoComplete="new-password" value={password} onChange={(e) => setPassword(e.target.value)} /></label>
        <ErrorBox message={error} /><button disabled={busy}>{busy ? "Enregistrement…" : "Enregistrer"}</button>
      </form>
    </main>
  );
}
