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
#   ./init.sh <projet> [app] --gh --demande      (ADR-066 § 4, à la place de --cles : seulement quand l'admin vous a
#     dit que le guichet est ouvert, et si vous avez déjà un projet sur la plateforme)
#     Crée lui-même les deux clés de déploiement (dev, prod), pose les clés publiques sur le dépôt en lecture seule,
#     scelle chaque clé privée pour son cluster (kubeseal, .github/homelab/sealing-<env>.pem) et dépose la demande de
#     projet sur le guichet (issue publique : projet, app, deux valeurs scellées). Aucune clé privée ne quitte ce
#     poste ni n'y reste. Confirmation avant toute écriture ; relancé, il dit où en est la demande, sans rien écrire.
#   ./init.sh --registre <compte-machine>   jeton de lecture d'une image privée, scellé pour dev et prod (après le
#                                           premier run livrer, puis à chaque renouvellement : .github/scripts/registre.sh)
# INIT_GH : commande à la place de gh ; INIT_GUICHET : dépôt du guichet à la place d'aslon/guichet (tests hors ligne).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
[ "${1:-}" != --registre ] || { shift; exec .github/scripts/registre.sh "$@"; }
GH="${INIT_GH:-gh}"
GUICHET="${INIT_GUICHET:-aslon/guichet}"
usage() { echo "usage: ./init.sh <projet> [app] [--gh [--cles <fichier> | --demande]] ; projet : minuscules et chiffres, le nom donné à l'admin${1:+ ($1)}" >&2; exit 2; }
TEAM="" APP="" AVEC_GH=0 CLES="" DEMANDE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --gh) AVEC_GH=1 ;;
    --demande) DEMANDE=1 ;;
    --cles) [ $# -ge 2 ] && [ -n "$2" ] || usage "--cles sans fichier"; CLES="$2"; shift ;;
    -*) usage "option inconnue $1" ;;
    *) if [ -z "$TEAM" ]; then TEAM="$1"; elif [ -z "$APP" ]; then APP="$1"; else usage "argument en trop : $1"; fi ;;
  esac
  shift
done
APP="${APP:-$TEAM}"
[ -z "$CLES" ] || [ "$AVEC_GH" = 1 ] || usage "--cles va avec --gh"
[ "$DEMANDE" = 0 ] || [ "$AVEC_GH" = 1 ] || usage "--demande va avec --gh"
[ "$DEMANDE" = 0 ] || [ -z "$CLES" ] || usage "--demande ou --cles, pas les deux : avec --demande, les clés sont créées ici"
N=3; [ "$AVEC_GH" = 0 ] || N=7
i=0; etape() { i=$((i + 1)); echo "[$i/$N] $1"; }

etape "Noms$([ "$AVEC_GH" = 0 ] || echo ", dépôt et prérequis")"
[[ "$TEAM" =~ ^[a-z0-9]+$ ]] || usage
[[ "$APP" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || { echo "app « $APP » : minuscules, chiffres et tirets, ni au début ni à la fin" >&2; exit 2; }
[ $(( ${#TEAM} + ${#APP} + 1 )) -le 63 ] || { echo "namespace $TEAM-$APP trop long (63 caractères au plus)" >&2; exit 2; }
[ $(( ${#APP} + 4 )) -le 63 ] || { echo "app « $APP » : 59 caractères au plus (noms d'hôte)" >&2; exit 2; }
if [ "$DEMANDE" = 1 ]; then
  # Les règles du guichet, plus strictes que celles du modèle : mieux vaut les lire ici que dans un refus public.
  [[ "$TEAM" =~ ^[a-z][a-z0-9]{1,30}$ ]] ||
    { echo "projet « $TEAM » : le guichet demande des minuscules et des chiffres, une lettre en tête, 2 à 31 caractères" >&2; exit 2; }
  [[ "$APP" =~ ^[a-z][a-z0-9-]{0,29}[a-z0-9]$ ]] ||
    { echo "app « $APP » : le guichet demande des minuscules, chiffres et tirets, une lettre en tête, 2 à 31 caractères" >&2; exit 2; }
fi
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
    git config --get-all credential.https://github.com.helper 2>/dev/null | grep 'gh auth git-credential' >/dev/null ||
      git config --get-all credential.helper 2>/dev/null | grep 'gh auth git-credential' >/dev/null ||
      { echo "git ne passe pas par gh pour github.com : gh auth setup-git" >&2; exit 1; }
  fi
  courriel="$(git config user.email || true)"
  [ -n "$courriel" ] || { echo "git user.email vide : git config --global user.email <adresse>" >&2; exit 1; }
  echo "dépôt $DEPOT (admin) ; commits au nom de $(git config user.name || echo '?') <$courriel>"
fi
if [ "$DEMANDE" = 1 ]; then
  for outil in kubeseal ssh-keygen; do
    command -v "$outil" >/dev/null || { echo "$outil introuvable (kubeseal : brew install kubeseal, ou https://github.com/bitnami-labs/sealed-secrets/releases)" >&2; exit 1; }
  done
  for env in dev prod; do
    [ -f ".github/homelab/sealing-$env.pem" ] ||
      { echo ".github/homelab/sealing-$env.pem absent : mettez à jour la chaîne de livraison (avertissement « Chaîne de livraison à mettre à jour »)" >&2; exit 1; }
  done
  LOGIN="$("$GH" api user --jq .login 2>/dev/null || true)"
  [[ "$LOGIN" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]] || { echo "compte connecté à gh illisible (gh auth status)" >&2; exit 1; }
  # Le guichet lit le dépôt à l'adresse <compte de la demande>/<projet>-deploy : il ne se choisit pas.
  [ "$(tr '[:upper:]' '[:lower:]' <<<"$DEPOT")" = "$(tr '[:upper:]' '[:lower:]' <<<"$LOGIN/$TEAM-deploy")" ] ||
    { echo "origin est $DEPOT : le guichet attend $LOGIN/$TEAM-deploy (dépôt de votre compte, nommé <projet>-deploy)" >&2; exit 1; }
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
  echo "Personnalisé pour le projet $TEAM, app $APP (namespace $TEAM-$APP, hôtes $APP.alson-dev.fr et $APP.alson-lab.fr)."
fi
if [ "$AVEC_GH" = 0 ]; then
  etape "Résultat"
  echo "Ensuite : git diff, puis une branche et une PR (README, étape 3)."
  exit 0
fi

etape "Clés de déploiement$([ "$DEMANDE" = 0 ] || echo " et demande au guichet")"
NUMERO="" ETAT=""
if [ "$DEMANDE" = 1 ]; then
  # Demandes de ce compte pour ce projet, la plus récente d'abord : « <n°> <open|closed> ». Le nom du projet est une
  # suite de minuscules et de chiffres (vérifié plus haut) : il entre tel quel dans le filtre.
  demandes="$("$GH" api "repos/$GUICHET/issues?creator=$LOGIN&state=all&per_page=100" \
    --jq ".[] | select(has(\"pull_request\") | not) | select((.body // \"\") | test(\"^### Projet\\\\s+$TEAM\\\\s+### App\")) | \"\\(.number) \\(.state)\"")" ||
    { echo "demandes de $LOGIN sur $GUICHET illisibles : rien n'est écrit, relancez" >&2; exit 1; }
  posees="$("$GH" api "repos/$DEPOT/keys" --jq '.[] | "\(.title) \(.read_only)"')" || { echo "clés de $DEPOT illisibles" >&2; exit 1; }
  nb_cles="$(grep -cxE 'argocd-(dev|prod) true' <<<"$posees" || true)"
  ouverte="$(grep -m1 ' open$' <<<"$demandes" || true)"; derniere="$(head -1 <<<"$demandes")"
  if [ -n "$ouverte" ]; then
    NUMERO="${ouverte%% *}"; ETAT=ouverte
    echo "demande n° $NUMERO déjà déposée : https://github.com/$GUICHET/issues/$NUMERO"
    echo "elle attend l'admin. Ne la modifiez pas et ne la commentez pas : elle serait refusée."
  elif [ -n "$derniere" ] && [ "$nb_cles" = 2 ]; then
    NUMERO="${derniere%% *}"; ETAT=close
    echo "demande n° $NUMERO close, deux clés en lecture seule sur $DEPOT : rien à faire."
    echo "Si elle a été refusée (lisez l'issue) : supprimez les clés argocd-dev et argocd-prod dans"
    echo "https://github.com/$DEPOT/settings/keys, puis relancez la même commande pour en déposer une nouvelle."
  elif grep -E '^argocd-(dev|prod) ' <<<"$posees" >/dev/null; then
    echo "des clés argocd-dev ou argocd-prod sont déjà posées sur $DEPOT, sans demande à votre nom pour $TEAM :" >&2
    echo "projet ouvert par une autre voie ? Sinon supprimez-les (https://github.com/$DEPOT/settings/keys), puis relancez." >&2
    exit 1
  else
    echo "Deux clés de déploiement en lecture seule vont être posées sur $DEPOT, et une demande déposée sur"
    echo "https://github.com/$GUICHET (public : projet $TEAM, app $APP, votre compte $LOGIN, deux valeurs scellées)."
    printf 'Continuer ? [o/N] '
    read -r rep || rep=""
    if [ "$rep" != o ] && [ "$rep" != O ]; then echo "rien n'est posé ni déposé : relancez la même commande quand vous voulez."
    else
      # Clés privées dans un dossier temporaire fermé, effacé à la sortie quoi qu'il arrive ; elles ne passent dans
      # aucun argument. Les deux valeurs sont scellées et vérifiées avant toute écriture sur GitHub.
      secrets="$(mktemp -d)"; chmod 700 "$secrets"; trap 'rm -rf "$secrets"' EXIT
      scelle_dev="" scelle_prod=""
      for env in dev prod; do
        ssh-keygen -q -t ed25519 -N "" -C "argocd-$env-$TEAM $DEPOT" -f "$secrets/$env"
        scelle="$(kubeseal --raw --cert ".github/homelab/sealing-$env.pem" --scope strict --namespace argocd \
          --name "repo-$TEAM" --from-file="$secrets/$env")" || { echo "kubeseal a échoué pour $env : rien n'est écrit" >&2; exit 1; }
        rm -f "$secrets/$env"
        [[ "$scelle" =~ ^[A-Za-z0-9+/]+={0,2}$ ]] && [ "${#scelle}" -ge 900 ] && [ "${#scelle}" -le 2000 ] ||
          { echo "valeur scellée de $env inattendue (${#scelle} caractères) : rien n'est écrit, signalez-le à l'admin" >&2; exit 1; }
        if [ "$env" = dev ]; then scelle_dev="$scelle"; else scelle_prod="$scelle"; fi
      done
      [ "$scelle_dev" != "$scelle_prod" ] || { echo "valeurs scellées identiques : rien n'est écrit" >&2; exit 1; }
      for env in dev prod; do
        "$GH" api -X POST "repos/$DEPOT/keys" -f "title=argocd-$env" -f "key=$(cut -d' ' -f1,2 "$secrets/$env.pub")" -F read_only=true >/dev/null ||
          { echo "clé argocd-$env refusée par GitHub : supprimez celles déjà posées (Deploy keys), puis relancez" >&2; exit 1; }
      done
      echo "deux clés en lecture seule posées sur $DEPOT (argocd-dev, argocd-prod)"
      printf '### Projet\n\n%s\n\n### App\n\n%s\n\n### Clé scellée dev\n\n%s\n\n### Clé scellée prod\n\n%s\n' \
        "$TEAM" "$APP" "$scelle_dev" "$scelle_prod" >"$secrets/corps.md"
      url="$("$GH" issue create --repo "$GUICHET" --title "Demande de projet" --body-file "$secrets/corps.md")" ||
        { echo "demande refusée par GitHub : supprimez les clés argocd-dev et argocd-prod (Deploy keys), puis relancez" >&2; exit 1; }
      rm -rf "$secrets"; trap - EXIT
      NUMERO="${url##*/}"; ETAT=ouverte
      echo "demande déposée : $url"
      echo "Ne la modifiez pas et ne la commentez pas : elle serait refusée."
    fi
  fi
elif [ -z "$CLES" ]; then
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
if "$GH" api "repos/$DEPOT/rulesets" --jq '.[].name' 2>/dev/null | grep -x main >/dev/null; then echo "ruleset main déjà là : rien à faire"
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
if [ "$DEMANDE" = 1 ]; then
  case "$ETAT" in
    ouverte) echo "  1. La demande n° $NUMERO attend l'admin : il lit la PR que le guichet prépare, puis la fusionne." ;;
    close) echo "  1. La demande n° $NUMERO est close : servie, ou refusée (le motif est sur l'issue)." ;;
    *) echo "  1. Aucune demande déposée : relancez la même commande pour la déposer." ;;
  esac
  echo "  2. Fusionner la PR de ce dépôt quand homelab / verifier dit OK."
  echo "  3. Relancer la même commande dit où en est la demande, sans rien écrire."
  echo "  4. Image privée : ./init.sh --registre <compte-machine> après le premier run livrer (README, étape 4)."
  exit 0
fi
echo "  1. Si ce n'est pas fait : la demande d'arrivée à l'admin (README), avec le nom exact $DEPOT."
[ -n "$CLES" ] || echo "  2. À la réception du message de l'admin : ./init.sh $TEAM $([ "$APP" = "$TEAM" ] || echo "$APP ")--gh --cles <fichier cles-$TEAM.pub>"
echo "  3. Fusionner la PR quand homelab / verifier dit OK, puis attendre le message « c'est ouvert » de l'admin."
echo "  4. Image privée : ./init.sh --registre <compte-machine> après le premier run livrer (README, étape 4)."
