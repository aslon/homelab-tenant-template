#!/usr/bin/env bash
# Personnalise le modèle pour votre projet, une fois, juste après la création du dépôt :
#   ./init.sh <projet> [app]      (app : le nom du projet par défaut ; un projet = un dépôt = une app)
#     Remplace monprojet et hello dans deploy/, .github/ et app/, renomme deploy/hello en deploy/<app>. Rien d'autre :
#     relisez le diff (git diff), puis commitez. Relancé avec les mêmes noms, il ne change rien.
#   ./init.sh <projet> [app] --gh [--cles <fichier cles-<projet>.pub>]      (ADR-063, recommandé)
#     En plus, avec gh connecté sur le compte admin du dépôt origin : vérifie les clés de déploiement collées dans
#     GitHub (--cles, le fichier reçu de l'admin), protège main (ruleset), règle Actions (PR de livraison permises,
#     jeton par défaut en lecture), ouvre la première PR après confirmation. Rien n'est fusionné. Relancé, il n'écrit
#     rien de plus : à relancer avec --cles à la réception du message de l'admin.
#   ./init.sh --registre <compte-machine>   jeton de lecture d'une image privée, scellé pour dev et prod (après le
#                                           premier run livrer, puis à chaque renouvellement : .github/scripts/registre.sh)
# INIT_GH : commande à la place de gh (tests hors ligne).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
[ "${1:-}" != --registre ] || { shift; exec .github/scripts/registre.sh "$@"; }
GH="${INIT_GH:-gh}"
usage() { echo "usage: ./init.sh <projet> [app] [--gh [--cles <fichier>]] ; projet : minuscules et chiffres, le nom donné à l'admin${1:+ ($1)}" >&2; exit 2; }
TEAM="" APP="" AVEC_GH=0 CLES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --gh) AVEC_GH=1 ;;
    --cles) [ $# -ge 2 ] && [ -n "$2" ] || usage "--cles sans fichier"; CLES="$2"; shift ;;
    -*) usage "option inconnue $1" ;;
    *) if [ -z "$TEAM" ]; then TEAM="$1"; elif [ -z "$APP" ]; then APP="$1"; else usage "argument en trop : $1"; fi ;;
  esac
  shift
done
APP="${APP:-$TEAM}"
[ -z "$CLES" ] || [ "$AVEC_GH" = 1 ] || usage "--cles va avec --gh"
N=3; [ "$AVEC_GH" = 0 ] || N=7
i=0; etape() { i=$((i + 1)); echo "[$i/$N] $1"; }

etape "Noms$([ "$AVEC_GH" = 0 ] || echo ", dépôt et prérequis")"
[[ "$TEAM" =~ ^[a-z0-9]+$ ]] || usage
[[ "$APP" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || { echo "app « $APP » : minuscules, chiffres et tirets, ni au début ni à la fin" >&2; exit 2; }
[ $(( ${#TEAM} + ${#APP} + 1 )) -le 63 ] || { echo "namespace $TEAM-$APP trop long (63 caractères au plus)" >&2; exit 2; }
[ $(( ${#APP} + 4 )) -le 63 ] || { echo "hôte $APP-dev.alson-lab.fr trop long (app : 59 caractères au plus)" >&2; exit 2; }
if [ "$AVEC_GH" = 1 ]; then
  command -v "$GH" >/dev/null || { echo "gh introuvable : https://cli.github.com, puis gh auth login" >&2; exit 1; }
  "$GH" auth status >/dev/null 2>&1 || { echo "gh n'est pas connecté : gh auth login" >&2; exit 1; }
  # Adresse brute d'origin (git config, pas git remote get-url : un insteadOf ne la change pas).
  origine="$(git config --get remote.origin.url || true)"
  [[ "$origine" =~ ^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)$ ]] ||
    { echo "origin « $origine » : dépôt GitHub attendu (gh repo create … --clone, README)" >&2; exit 1; }
  DEPOT="${BASH_REMATCH[2]}/${BASH_REMATCH[3]%.git}"
  admin="$("$GH" api "repos/$DEPOT" --jq .permissions.admin 2>/dev/null || true)"
  [ "$admin" = true ] || { echo "$DEPOT : le compte connecté à gh n'en est pas admin (gh auth status, gh auth switch)" >&2; exit 1; }
  if [[ "$origine" == https://* ]]; then
    # Pousser .github/workflows/ en https demande le scope workflow ; git doit passer par gh (jamais de jeton recopié).
    portees="$("$GH" api -i user 2>/dev/null | sed -nE 's/^[Xx]-[Oo][Aa]uth-[Ss]copes: *(.*)$/\1/p' | tr -d '\r')"
    [ -z "$portees" ] || [[ ",$(tr -d ' ' <<<"$portees")," == *,workflow,* ]] ||
      { echo "gh n'a pas le scope workflow (nécessaire pour pousser .github/workflows en https) : gh auth refresh -s workflow" >&2; exit 1; }
    git config --get-all credential.https://github.com.helper 2>/dev/null | grep -q 'gh auth git-credential' ||
      git config --get-all credential.helper 2>/dev/null | grep -q 'gh auth git-credential' ||
      { echo "git ne passe pas par gh pour github.com : gh auth setup-git" >&2; exit 1; }
  fi
  courriel="$(git config user.email || true)"
  [ -n "$courriel" ] || { echo "git user.email vide : git config --global user.email <adresse>" >&2; exit 1; }
  echo "dépôt $DEPOT (admin) ; commits au nom de $(git config user.name || echo '?') <$courriel>"
fi

etape "Remplacements"
deja=0
if ! grep -rqw monprojet deploy .github app 2>/dev/null; then
  if [ -d "deploy/$APP" ] && grep -qE "^ +team: $TEAM( |$)" "deploy/$APP/dev/kustomization.yaml" 2>/dev/null; then
    echo "déjà personnalisé pour $TEAM/$APP : rien à faire"; deja=1
    [ "$AVEC_GH" = 1 ] || exit 0
  else
    echo "modèle déjà personnalisé avec d'autres noms : refaites-le depuis le modèle d'origine" >&2; exit 1
  fi
fi
if [ "$deja" = 0 ]; then
  [ "$APP" = hello ] || { [ ! -e "deploy/$APP" ] || { echo "deploy/$APP existe déjà" >&2; exit 1; }; mv deploy/hello "deploy/$APP"; }
  # perl plutôt que sed : \b (mot entier) est le même sur macOS, Linux et Git pour Windows. hello-page et hello-dev
  # changent aussi (le tiret coupe le mot), « Hello » de la page reste.
  while IFS= read -r f; do
    T="$TEAM" A="$APP" perl -pi -e 's/\bmonprojet\b/$ENV{T}/g; s/\bhello\b/$ENV{A}/g' "$f"
  done < <(grep -rlwE 'monprojet|hello' deploy .github app)
  grep -rqw monprojet deploy .github app && { echo "monprojet encore présent : signalez-le à l'admin" >&2; exit 1; }
  echo "Personnalisé pour le projet $TEAM, app $APP (namespace $TEAM-$APP, hôtes $APP-dev.alson-lab.fr et $APP.alson-lab.fr)."
fi
if [ "$AVEC_GH" = 0 ]; then
  etape "Résultat"
  echo "Ensuite : git diff, puis une branche et une PR (README, étape 3)."
  exit 0
fi

etape "Clés de déploiement"
if [ -z "$CLES" ]; then
  echo "pas de --cles : relancez avec --cles <fichier> à la réception du message de l'admin (cles-$TEAM.pub)."
else
  [ -f "$CLES" ] || { echo "$CLES introuvable" >&2; exit 1; }
  ! grep -q PRIVATE "$CLES" || { echo "$CLES contient une clé privée : refusé, ne l'envoyez à personne et prévenez l'admin" >&2; exit 1; }
  [ "$(grep -c . "$CLES")" = 2 ] || { echo "$CLES : deux lignes attendues (une clé dev, une clé prod)" >&2; exit 1; }
  cles=()
  for env in dev prod; do
    l="$(grep -E "^ssh-ed25519 [A-Za-z0-9+/=]+ argocd-$env-$TEAM [^ ]+$" "$CLES" || true)"
    [ -n "$l" ] || { echo "$CLES : clé argocd-$env-$TEAM introuvable (fichier d'un autre projet ?)" >&2; exit 1; }
    note="${l##* }"
    [ "$(tr '[:upper:]' '[:lower:]' <<<"$note")" = "$(tr '[:upper:]' '[:lower:]' <<<"$DEPOT")" ] ||
      { echo "$CLES : clé $env prévue pour le dépôt $note, origin est $DEPOT : refusé (vérifiez le nom donné à l'admin)" >&2; exit 1; }
    cles+=("$(cut -d' ' -f1,2 <<<"$l")")
  done
  # posees : « <type> <clé> <read_only> » par clé posée sur le dépôt (lecture seule de l'API).
  verifier() {
    local posees c manque=0
    posees="$("$GH" api "repos/$DEPOT/keys" --jq '.[] | "\(.key) \(.read_only)"')" || { echo "clés de $DEPOT illisibles" >&2; exit 1; }
    for c in "${cles[@]}"; do
      if grep -qxF "$c true" <<<"$posees"; then :
      elif grep -qxF "$c false" <<<"$posees"; then
        echo "clé ${c:0:30}… posée en écriture : supprimez-la dans Deploy keys et recollez-la sans cocher « Allow write access »" >&2; exit 1
      else manque=1; fi
    done
    return "$manque"
  }
  if verifier; then echo "deux clés en lecture seule sur $DEPOT : rien à faire"
  else
    echo "Collez ces deux clés dans https://github.com/$DEPOT/settings/keys → Add deploy key (titres argocd-dev et"
    echo "argocd-prod, « Allow write access » décoché) :"
    printf '  %s\n' "${cles[@]}"
    printf 'Entrée quand c'\''est fait : '; read -r _ || true
    verifier || { echo "clés toujours absentes de $DEPOT : posez-les, puis relancez la même commande" >&2; exit 1; }
    echo "deux clés en lecture seule sur $DEPOT"
  fi
fi

etape "Protection de main (ruleset)"
if "$GH" api "repos/$DEPOT/rulesets" --jq '.[].name' 2>/dev/null | grep -qx main; then echo "ruleset main déjà là : rien à faire"
elif sortie="$("$GH" api -X POST "repos/$DEPOT/rulesets" --input - 2>&1 <<'JSON'
{"name":"main","target":"branch","enforcement":"active",
 "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}},
 "rules":[{"type":"deletion"},{"type":"non_fast_forward"},
  {"type":"pull_request","parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":false,
   "require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":false}},
  {"type":"required_status_checks","parameters":{"strict_required_status_checks_policy":false,
   "required_status_checks":[{"context":"homelab / verifier","integration_id":15368}]}}]}
JSON
)"; then echo "ruleset main posé : PR obligatoire, check homelab / verifier, ni suppression ni force-push"
elif grep -q 'Upgrade to GitHub Pro' <<<"$sortie"; then
  echo "AVERTISSEMENT : aucune protection de main sans GitHub Pro (≈ 4 \$/mois) pour un dépôt privé. Sans elle, une"
  echo "  fusion sans PR ni check, ou une poussée d'un workflow, part en dev et en prod ; les règles d'admission des"
  echo "  clusters s'appliquent toujours. Recopiez cet avertissement à l'admin ; relancez après le passage à Pro."
else
  echo "ruleset refusé par GitHub : $(tail -1 <<<"$sortie")" >&2; exit 1
fi

etape "Réglages Actions (PR de livraison permises, jeton par défaut en lecture)"
reglage="$("$GH" api "repos/$DEPOT/actions/permissions/workflow" --jq '"\(.default_workflow_permissions) \(.can_approve_pull_request_reviews)"')" ||
  { echo "réglages Actions de $DEPOT illisibles" >&2; exit 1; }
if [ "$reglage" = "read true" ]; then echo "déjà réglé : rien à faire"
else
  "$GH" api -X PUT "repos/$DEPOT/actions/permissions/workflow" -f default_workflow_permissions=read \
    -F can_approve_pull_request_reviews=true >/dev/null
  echo "réglé : Allow GitHub Actions to create and approve pull requests, jeton par défaut en lecture"
fi

etape "Première PR"
branche="init-$TEAM"
url="$("$GH" pr list --repo "$DEPOT" --head "$branche" --state all --json url --jq '.[0].url // ""')"
if [ -n "$url" ]; then echo "PR déjà ouverte : $url"
elif [ -z "$(git status --porcelain)" ] && [ "$(git rev-parse --abbrev-ref HEAD)" != "$branche" ]; then
  echo "rien à proposer (aucun changement)"
else
  git status --short | sed 's/^/  /' | head -20
  printf 'Commit de %s, branche %s, PR vers main de %s ? [o/N] ' "$courriel" "$branche" "$DEPOT"
  read -r rep || rep=""
  if [ "$rep" != o ] && [ "$rep" != O ]; then echo "rien n'est poussé : relancez la même commande quand vous voulez."
  else
    git switch -q -c "$branche" 2>/dev/null || git switch -q "$branche"
    git add -A
    git diff --cached --quiet || git commit -q -m "Personnalisation du modèle pour $TEAM/$APP"
    # Sortie du push gardée pour l'échec seulement (GitHub y ajoute ses lignes « remote: » de suggestion de PR).
    sortie="$(git push -q -u origin "$branche" 2>&1)" || { echo "$sortie" >&2; echo "push refusé : rien n'est ouvert" >&2; exit 1; }
    url="$("$GH" pr create --repo "$DEPOT" --base main --head "$branche" --title "Personnalisation du modèle pour $TEAM/$APP" \
      --body "Personnalisation par ./init.sh $TEAM $APP --gh (ADR-063). Le check homelab / verifier doit dire OK $APP/dev et OK $APP/prod.")"
    echo "PR ouverte : $url"
  fi
fi

etape "Reste à faire"
echo "  1. Si ce n'est pas fait : la demande d'arrivée à l'admin (README), avec le nom exact $DEPOT."
[ -n "$CLES" ] || echo "  2. À la réception du message de l'admin : ./init.sh $TEAM $([ "$APP" = "$TEAM" ] || echo "$APP ")--gh --cles <fichier cles-$TEAM.pub>"
echo "  3. Fusionner la PR quand homelab / verifier dit OK, puis attendre le message « c'est ouvert » de l'admin."
echo "  4. Image privée : ./init.sh --registre <compte-machine> après le premier run livrer (README, étape 4)."
