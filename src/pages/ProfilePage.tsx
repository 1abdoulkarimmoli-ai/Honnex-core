import { useEffect, useState, type FormEvent } from "react";
import { api } from "../lib/api";
import { useAuth } from "../features/AuthContext";
import { useAsync } from "../lib/useAsync";
import { toUserMessage } from "../lib/errors";
import { isValidFullName } from "../lib/validation";
import { ErrorBox, Loading, SuccessBox } from "../components/ui";

export function ProfilePage() {
  const { user } = useAuth();
  const uid = user?.id ?? "";
  const { data, loading, errorMessage, reload } = useAsync(() => api.getProfile(uid), [uid]);
  const [fullName, setFullName] = useState(""); const [phone, setPhone] = useState("");
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);
  useEffect(() => { if (data) { setFullName(data.full_name ?? ""); setPhone(data.phone ?? ""); } }, [data]);

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(null); setOk(null);
    if (!isValidFullName(fullName)) return setError("Saisissez un nom (120 caractères maximum).");
    if (phone.length > 30) return setError("Téléphone trop long.");
    setBusy(true);
    try { await api.updateProfile(uid, { full_name: fullName.trim(), phone: phone.trim() || null }); setOk("Profil mis à jour."); await reload(); }
    catch (err) { setError(toUserMessage(err)); } finally { setBusy(false); }
  }
  if (loading) return <Loading />;
  return (
    <section className="card narrow"><h1>Mon profil</h1>
      <ErrorBox message={errorMessage} />
      <form onSubmit={submit} noValidate>
        <label>Email<input value={data?.email ?? user?.email ?? ""} disabled /></label>
        <label>Nom complet<input value={fullName} onChange={(e) => setFullName(e.target.value)} /></label>
        <label>Téléphone (facultatif)<input value={phone} onChange={(e) => setPhone(e.target.value)} /></label>
        <ErrorBox message={error} /><SuccessBox message={ok} />
        <button disabled={busy}>{busy ? "Enregistrement…" : "Enregistrer"}</button>
      </form>
    </section>
  );
}
