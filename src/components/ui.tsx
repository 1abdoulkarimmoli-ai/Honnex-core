import { useState, type ReactNode } from "react";
import { Navigate, useLocation } from "react-router-dom";
import { useAuth } from "../features/AuthContext";

export function Loading({ label = "Chargement…" }: { label?: string }) {
  return <p role="status" className="muted">{label}</p>;
}
export function ErrorBox({ message }: { message: string | null }) {
  return message ? <p role="alert" className="alert error">{message}</p> : null;
}
export function SuccessBox({ message }: { message: string | null }) {
  return message ? <p role="status" className="alert success">{message}</p> : null;
}
export function Empty({ children }: { children: ReactNode }) {
  return <p className="empty">{children}</p>;
}
export function Denied() {
  return <div className="alert error" role="alert"><strong>Accès refusé.</strong> Vous n'avez pas les droits nécessaires ou cette organisation n'existe pas.</div>;
}

/** Bouton à double confirmation pour les opérations sensibles. */
export function ConfirmButton({ label, confirmLabel = "Confirmer", onConfirm, disabled }:
  { label: string; confirmLabel?: string; onConfirm: () => void | Promise<void>; disabled?: boolean }) {
  const [armed, setArmed] = useState(false);
  if (!armed) return <button type="button" className="danger" disabled={disabled} onClick={() => setArmed(true)}>{label}</button>;
  return (
    <span className="inline">
      <button type="button" className="danger" onClick={() => { setArmed(false); void onConfirm(); }}>{confirmLabel}</button>
      <button type="button" onClick={() => setArmed(false)}>Annuler</button>
    </span>
  );
}

export function RequireAuth({ children }: { children: ReactNode }) {
  const { session, loading } = useAuth();
  const location = useLocation();
  if (loading) return <Loading />;
  if (!session) return <Navigate to="/connexion" replace state={{ from: location.pathname + location.search + location.hash }} />;
  return <>{children}</>;
}
