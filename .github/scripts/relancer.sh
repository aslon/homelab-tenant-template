#!/usr/bin/env bash
# Après la fusion d'une PR « prod: <app> sha-<12> » : relance le job « fumée prod » du run livrer qui a construit ce
# tag, pour que tout le chemin (build → dev → fumée dev → PR prod → fumée prod) tienne sur le graphe d'un seul run.
# Imprime « <app> prod » si la relance est faite (fumee ne refait pas ce test) ; rien sinon, code 0 : pas une PR de
# livraison, run introuvable ou de plus de 30 jours, PR prod non ouverte par ce run (promouvoir), API en erreur. fumee
# fait alors le test lui-même. Utilise gh (GH_TOKEN avec actions: write, GH_REPO = propriétaire/dépôt).
#   relancer.sh <message du commit fusionné>
set -uo pipefail
message="$1"
[[ "$message" =~ ^prod:\ ([a-z0-9-]+)\ sha-([0-9a-f]{12})( |$) ]] || exit 0
app="${BASH_REMATCH[1]}" court="${BASH_REMATCH[2]}"
pas="${RELANCE_PAS:-10}"
abandon() { echo "::notice title=Fumée prod hors du run livrer::$1 ; le test est fait par ce workflow." >&2; exit 0; }

run="$(gh run list --workflow livrer.yml --limit 100 --json databaseId,headSha \
  --jq "[.[] | select(.headSha | startswith(\"$court\"))][0].databaseId // empty" 2>/dev/null)" || abandon "runs livrer illisibles"
[ -n "$run" ] || abandon "aucun run livrer pour sha-$court"
# Le run se termine quelques secondes après avoir ouvert la PR prod : l'attendre, 3 minutes au plus.
for _ in $(seq 18); do
  etat="$(gh api "repos/$GH_REPO/actions/runs/$run" --jq .status 2>/dev/null)" || abandon "run $run illisible"
  [ "$etat" = completed ] && break
  sleep "$pas"
done
[ "$etat" = completed ] || abandon "run $run toujours en cours"
jobs="$(gh api "repos/$GH_REPO/actions/runs/$run/jobs" --jq '.jobs' 2>/dev/null)" || abandon "jobs du run $run illisibles"
[ "$(jq -r '[.[] | select(.name | startswith("PR prod"))][0].conclusion // empty' <<<"$jobs")" = success ] ||
  abandon "le run $run n'a pas ouvert de PR prod (promouvoir ou dev non vérifiée)"
job="$(jq -r '[.[] | select(.name | startswith("fumée prod"))][0].id // empty' <<<"$jobs")"
[ -n "$job" ] || abandon "run $run sans job « fumée prod » (livrer antérieur à la v1.8.0)"
gh api -X POST "repos/$GH_REPO/actions/jobs/$job/rerun" >/dev/null 2>&1 || abandon "relance du run $run refusée (plus de 30 jours ?)"
echo "::notice title=Fumée prod dans le run livrer::$app sha-$court : job relancé dans https://github.com/$GH_REPO/actions/runs/$run" >&2
echo "$app prod"
