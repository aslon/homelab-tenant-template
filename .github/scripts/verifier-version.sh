#!/usr/bin/env bash
# Vérifie qu'une release publiée peut partir en prod (workflow publier) : son commit a une image sha-<12> sur le
# registre, c'est elle qui est en dev (même tag, même digest), et le run livrer de ce commit a réussi sa fumée de dev.
# Sinon : release remise en brouillon, tag supprimé, erreur expliquée (aucune version publiée sans prod). Si tout va
# bien : nom, tag et digest dans $GITHUB_OUTPUT, et la version ajoutée comme second nom de la même image (même digest,
# sans reconstruire). Utilise gh (GH_TOKEN : contents: write, actions: read ; GH_REPO), docker connecté au registre,
# et le dépôt à jour de main (deploy/).
#   APP=… VERSION=v1.4.1 SHA=<commit tagué> RELEASE_ID=… OWNER=… verifier-version.sh
set -euo pipefail
court="${SHA::12}" nom="ghcr.io/$(tr "[:upper:]" "[:lower:]" <<<"$OWNER")/$APP"
tag="sha-$court"

refuser() {
  echo "::error title=Version $VERSION refusée::$1 La release est remise en brouillon et son tag supprimé : corrigez, puis publiez-la de nouveau (Releases)."
  gh api -X PATCH "repos/$GH_REPO/releases/$RELEASE_ID" -F draft=true >/dev/null || echo "::warning::release non remise en brouillon : faites-le à la main."
  gh api -X DELETE "repos/$GH_REPO/git/refs/tags/$VERSION" >/dev/null || echo "::warning::tag $VERSION non supprimé : supprimez-le à la main."
  exit 1
}

digest="$(docker buildx imagetools inspect "$nom:$tag" --format '{{json .Manifest}}' 2>/dev/null | jq -r .digest)" || digest=""
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] ||
  refuser "Aucune image $nom:$tag : le commit ${court} de la release n'a pas été construit par livrer (cible changée à la main ?)."

read -r _ tag_dev digest_dev < <(.github/scripts/image.sh lire "deploy/$APP/dev/kustomization.yaml")
[ "$tag_dev" = "$tag" ] && [ "$digest_dev" = "$digest" ] ||
  refuser "Dev a $tag_dev, pas $tag : seule la version qui tourne en dev peut partir en prod (dev a bougé depuis le brouillon ?)."

runs="$(gh api "repos/$GH_REPO/actions/workflows/livrer.yml/runs?head_sha=$SHA&per_page=20" --jq '.workflow_runs[].id')" || runs=""
verifie=""
for run in $runs; do
  c="$(gh api "repos/$GH_REPO/actions/runs/$run/jobs" --jq '[.jobs[] | select(.name == "fumée dev")][0].conclusion // empty')" || c=""
  [ "$c" = success ] && { verifie="$run"; break; }
done
[ -n "$verifie" ] || refuser "Aucun run livrer du commit ${court} n'a réussi sa fumée de dev."

# Badge « Latest » des Releases = la version en prod : GitHub vient de le donner à cette version, pas encore en prod ;
# il revient à la release qui tourne en prod (la fumée prod le rendra à celle-ci). Sans release en prod : inchangé.
read -r _ tag_prod _ < <(.github/scripts/image.sh lire "deploy/$APP/prod/kustomization.yaml")
for v in $(gh api "repos/$GH_REPO/releases?per_page=20" --jq '.[] | select(.draft | not) | "\(.id),\(.tag_name)"' 2>/dev/null); do
  [ "${v#*,}" != "$VERSION" ] || continue
  c="$(gh api "repos/$GH_REPO/commits/${v#*,}" --jq .sha 2>/dev/null)" || continue
  if [ "sha-${c::12}" = "$tag_prod" ]; then
    gh api -X PATCH "repos/$GH_REPO/releases/${v%%,*}" -f make_latest=true >/dev/null 2>&1 || true
    break
  fi
done

docker buildx imagetools create -t "$nom:$VERSION" "$nom:$tag@$digest" >/dev/null 2>&1 ||
  echo "::warning title=Nom $VERSION non ajouté à l'image::$nom:$tag reste la seule référence (sans effet sur le déploiement)."
[ -z "${GITHUB_OUTPUT:-}" ] || printf 'nom=%s\ntag=%s\ndigest=%s\nrun_dev=%s\n' "$nom" "$tag" "$digest" "$verifie" >>"$GITHUB_OUTPUT"
echo "Version $VERSION = $nom:$tag@$digest, vérifiée en dev (run livrer $verifie)."
