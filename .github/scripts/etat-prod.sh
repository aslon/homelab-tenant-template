#!/usr/bin/env bash
# État de la prod d'une version, visible hors du run (workflow publier) : statut « prod » du commit de la version
# (jaune à valider, vert vérifiée, rouge en échec, à côté du commit dans l'historique et sur la page de la release) et
# première ligne des notes de la release ; vérifiée, elle devient la « Latest » des Releases (la version en prod,
# colonne de droite du dépôt). Jamais d'échec : un état non écrit donne un avertissement.
# Utilise gh (GH_TOKEN : statuses: write, contents: write ; GH_REPO).
#   etat-prod.sh attente|verifiee|echec <version> <sha> <release id> <lien : PR prod ou app>
set -uo pipefail
etat="$1" version="$2" sha="$3" release="$4" lien="$5"
case "$etat" in
  attente) statut=pending description="à valider : fusionnez la PR prod" ligne="⏳ **Prod : à valider** — fusionnez la PR $lien" ;;
  verifiee) statut=success description="en prod, vérifiée" ligne="✅ **En prod depuis le $(TZ=Europe/Paris date '+%d/%m/%Y à %H:%M')** — $lien" ;;
  echec) statut=failure description="fumée prod en échec" ligne="❌ **Prod : fumée en échec** — voir le run publier" ;;
  *) echo "état inconnu : $etat" >&2; exit 2 ;;
esac
gh api -X POST "repos/$GH_REPO/statuses/$sha" -f state="$statut" -f context=prod -f "description=$version $description" \
  -f "target_url=$lien" >/dev/null || echo "::warning title=Statut prod non écrit::commit $sha"
corps="$(gh api "repos/$GH_REPO/releases/$release" --jq .body)" || { echo "::warning title=Release $version illisible::"; exit 0; }
corps="$(grep -vE '^(⏳|✅|❌) \*\*' <<<"$corps" || true)" # l'état précédent, remplacé
latest=(); [ "$etat" != verifiee ] || latest=(-f make_latest=true)
gh api -X PATCH "repos/$GH_REPO/releases/$release" ${latest[@]+"${latest[@]}"} -f "body=$ligne

$corps" >/dev/null || echo "::warning title=Notes de $version non mises à jour::"
