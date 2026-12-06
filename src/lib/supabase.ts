import { createClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

/** Non nul si la configuration est incomplète : l'interface l'affiche au lieu d'une page blanche. */
export const configError: string | null =
  !url || !anonKey
    ? "Configuration manquante : définissez VITE_SUPABASE_URL et VITE_SUPABASE_ANON_KEY (clé publique uniquement) dans le fichier .env, puis relancez « npm run dev »."
    : null;

export const supabase = createClient(url ?? "http://localhost:0", anonKey ?? "missing-key", {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
});
