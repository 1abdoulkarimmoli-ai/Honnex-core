import { useState, type FormEvent } from "react";
import { supabase } from "../lib/supabase";
import { useAuth } from "../features/AuthContext";
import { ErrorBox } from "./ui";

/** Demande de ressaisir le mot de passe : une connexion récente est exigée pour les actions critiques. */
export function ReauthBox({ onDone }: { onDone: () => void }) {
  const { user } = useAuth();
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null);
    if (!user?.email || !password) return setError("Saisissez votre mot de passe.");
    setBusy(true);
    const { error: err } = await supabase.auth.signInWithPassword({ email: user.email, password });
    setBusy(false);
    if (err) return setError("Mot de passe incorrect.");
    setPassword("");
    onDone();
  }
  return (
    <form onSubmit={submit} noValidate className="card">
      <p><strong>Confirmation de sécurité.</strong> Pour cette action, ressaisissez votre mot de passe.</p>
      <label>Mot de passe<input type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} /></label>
      <ErrorBox message={error} />
      <button disabled={busy}>{busy ? "Vérification…" : "Confirmer mon identité"}</button>
    </form>
  );
}
