#!/usr/bin/env bash
# Vérification Phase 1 : exécute réellement les contrôles et écrit les résultats dans verify-phase1.log.
# Usage : bash scripts/verify-phase1.sh   (depuis la racine du projet)
# Sécurité : le reset de base n'est lancé que sur une base LOCALE (supabase start). Jamais sur HOMNEX distant.
set -u
LOG=verify-phase1.log
: > "$LOG"
FAILED=0
step() {
  local name="$1"; shift
  echo "=== $name ===" | tee -a "$LOG"
  if "$@" >>"$LOG" 2>&1; then echo "PASS  $name" | tee -a "$LOG"; else echo "FAIL  $name (détails dans $LOG)" | tee -a "$LOG"; FAILED=1; fi
}

step "npm ping (réseau)" npm ping
step "npm install" npm install --no-audit --no-fund
if [ -f package-lock.json ]; then echo "INFO  package-lock.json présent : à commiter" | tee -a "$LOG"; else echo "FAIL  package-lock.json absent" | tee -a "$LOG"; FAILED=1; fi
step "typecheck" npm run typecheck
step "lint" npm run lint
step "tests unitaires (Vitest)" npm test
step "build" env VITE_SUPABASE_URL=https://example.supabase.co VITE_SUPABASE_ANON_KEY=ci-placeholder npm run build

if command -v supabase >/dev/null 2>&1 && command -v docker >/dev/null 2>&1 && command -v psql >/dev/null 2>&1; then
  step "supabase start (local)" supabase start
  step "supabase db reset (base LOCALE, rejeu des 5 migrations)" supabase db reset
  DB_URL=$(supabase status -o env 2>/dev/null | grep '^DB_URL=' | cut -d= -f2- | tr -d '"')
  case "$DB_URL" in
    *127.0.0.1*|*localhost*)
      echo "=== suite SQL de sécurité (125 vérifications) ===" | tee -a "$LOG"
      OUT=$(psql "$DB_URL" -f supabase/tests/security_suite.sql 2>&1); echo "$OUT" >> "$LOG"
      if echo "$OUT" | grep -q 'RESULT total=125 fail=0'; then echo "PASS  suite SQL : total=125 fail=0" | tee -a "$LOG"
      else echo "FAIL  suite SQL (voir $LOG)" | tee -a "$LOG"; FAILED=1; fi;;
    *) echo "FAIL  URL de base non locale : suite SQL non lancée par sécurité" | tee -a "$LOG"; FAILED=1;;
  esac
else
  echo "SKIP  base locale : supabase, docker et psql requis" | tee -a "$LOG"; FAILED=1
fi

echo "--- git ---" | tee -a "$LOG"; git status --short 2>&1 | tee -a "$LOG" | head -20
if [ "$FAILED" -eq 0 ]; then echo "RÉSULTAT : tous les contrôles ont réussi" | tee -a "$LOG"; else echo "RÉSULTAT : des contrôles ont échoué ou été ignorés (voir ci-dessus)" | tee -a "$LOG"; fi
exit "$FAILED"
