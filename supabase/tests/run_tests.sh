#!/usr/bin/env bash
# Exécute chaque suite dans sa propre transaction (annulée à la fin). Usage : DATABASE_URL=... bash supabase/tests/run_tests.sh
# Le message final « RESULT total=N fail=M » est une erreur VOULUE qui déclenche le rollback.
# À lancer sur une base locale/jetable ou de développement (jamais de données de test conservées).
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
: "${DATABASE_URL:?définir DATABASE_URL}"
FAIL=0
for f in "$DIR"/suites/*.sql; do
  OUT=$(cat "$DIR/00_harness.sql" "$f" <(printf 'select pg_temp.report();\nrollback;\n') | psql "$DATABASE_URL" -v ON_ERROR_STOP=0 -X -q 2>&1)
  LINE=$(echo "$OUT" | grep -m1 'RESULT total=')
  echo "$(basename "$f") : ${LINE:-aucun résultat (voir ci-dessous)}"
  echo "$LINE" | grep -q 'fail=0' || { FAIL=1; echo "$OUT" | grep -E 'FAIL|ERROR' | head -20; }
done
exit $FAIL
