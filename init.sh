#!/usr/bin/env bash
# Personnalise le modèle pour votre projet, une fois, juste après la création du dépôt :
#   ./init.sh                     (ADR-068, le plus simple : aucun argument, il pose les questions)
#     Nom du projet (proposé d'après origin), puis : projet standard (vous seul membre, prod ouverte, ressources
#     d'office) ? Si oui, il enchaîne sur --gh --demande (le guichet), une fois votre compte admis par l'admin.
#     Sinon il demande les membres, l'image, la prod et vos besoins, écrit ../demande-<projet>.yaml (à envoyer à
#     l'admin) et enchaîne sur --gh. La voie choisie est notée dans la configuration git du dépôt
#     (homelab.voie) : relancé, il ne repose pas les questions et dit où vous en êtes.
#   ./init.sh <projet> [app]      (app : le nom du projet par défaut ; un projet = un dépôt = une app)
#     Remplace monprojet et hello dans deploy/, .github/ et app/, renomme deploy/hello en deploy/<app>. Rien d'autre :
#     relisez le diff (git diff), puis commitez. Relancé avec les mêmes noms, il ne change rien.
#   ./init.sh <projet> [app] --gh [--cles <fichier cles-<projet>.pub>]      (ADR-063, recommandé)
#     En plus, avec gh connecté sur le compte admin du dépôt origin : vérifie les clés de déploiement collées dans
#     GitHub (--cles, le fichier reçu de l'admin), protège main (ruleset), règle Actions (PR de livraison permises,
#     jeton par défaut en lecture), ouvre la première PR après confirmation. Rien n'est fusionné. Relancé, il n'écrit
#     rien de plus : à relancer avec --cles à la réception du message de l'admin.
#   ./init.sh <projet> [app] --gh --demande      (ADR-066 § 4, à la place de --cles : une fois votre compte admis
#     par l'admin ; guide du kit, « Démarrer en détail »)
#     Crée lui-même les deux clés de déploiement (dev, prod), pose les clés publiques sur le dépôt en lecture seule,
#     scelle chaque clé privée pour son cluster (kubeseal, .github/homelab/sealing-<env>.pem) et dépose la demande de
#     projet sur le guichet (issue publique : projet, app, deux valeurs scellées). Aucune clé privée ne quitte ce
#     poste ni n'y reste. Confirmation avant toute écriture. Relancé, il dit où en est la demande ; quand le projet
#     est ouvert (https://<app>.alson-dev.fr/health ne rend plus le 404 de la plateforme), il propose de fermer la
#     demande, et n'écrit rien d'autre.
#   ./init.sh --registre <compte-machine>   jeton de lecture d'une image privée, scellé pour dev et prod (après le
#                                           premier run livrer, puis à chaque renouvellement : .github/scripts/registre.sh)
# INIT_GH : commande à la place de gh ; INIT_GUICHET : dépôt du guichet à la place d'aslon/guichet (tests hors ligne).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# Outils posés par demarrer.sh dans ~/.local/bin (ADR-069) : le dossier passe en tête du PATH quand la commande du
# PATH manque ou ne tourne pas (raccourci d'un gestionnaire de versions sans version réglée, par exemple).
# Un gh du PATH qui tourne est gardé par son chemin complet : un autre gh de ~/.local/bin ne passe pas devant lui.
GH_DU_PATH=""; ! gh --version </dev/null >/dev/null 2>&1 || GH_DU_PATH="$(command -v gh)"
for outil in gh kubeseal; do
  if ! "$outil" --version </dev/null >/dev/null 2>&1 && "$HOME/.local/bin/$outil" --version </dev/null >/dev/null 2>&1; then
    PATH="$HOME/.local/bin:$PATH"; break
  fi
done
[ "${1:-}" != --registre ] || { shift; exec .github/scripts/registre.sh "$@"; }
GH="${INIT_GH:-${GH_DU_PATH:-gh}}"
GUICHET="${INIT_GUICHET:-aslon/guichet}"
CURL="${INIT_CURL:-curl}"
usage() { echo "usage: ./init.sh <projet> [app] [--gh [--cles <fichier> | --demande]] ; projet : minuscules et chiffres, le nom donné à l'admin${1:+ ($1)}" >&2; exit 2; }
TEAM="" APP="" AVEC_GH=0 CLES="" DEMANDE=0 FICHIER_DEMANDE=""
SANS_ARG=0; [ $# -gt 0 ] || SANS_ARG=1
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

# Mode à questions (ADR-068 § 3) : aucune option à connaître. Sans réponse (entrée fermée), rien n'est écrit.
LOGIN_RE='^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$'
minuscules() { tr '[:upper:]' '[:lower:]' <<<"$1"; }
if [ "$SANS_ARG" = 1 ]; then
  command -v "$GH" >/dev/null ||
    { echo "gh introuvable : ./demarrer.sh --prerequis l'installe et le connecte (ou https://cli.github.com, puis gh auth login). Sans gh : ./init.sh <projet> (guide du kit, « Les mêmes gestes à la main »)" >&2; exit 1; }
  "$GH" auth status >/dev/null 2>&1 || { echo "gh n'est pas connecté : gh auth login" >&2; exit 1; }
  moi="$("$GH" api user --jq .login 2>/dev/null || true)"
  [[ "$moi" =~ $LOGIN_RE ]] || { echo "compte connecté à gh illisible (gh auth status)" >&2; exit 1; }
  origine="$(git config --get remote.origin.url || true)"
  [[ "$origine" =~ ^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)$ ]] ||
    { echo "origin « $origine » : dépôt GitHub attendu (gh repo create … --clone, README)" >&2; exit 1; }
  depot_q="${BASH_REMATCH[2]}/${BASH_REMATCH[3]%.git}"
  propose=""; if [[ "${depot_q#*/}" =~ ^([a-z][a-z0-9]{1,30})-deploy$ ]]; then propose="${BASH_REMATCH[1]}"; fi
  voie="$(git config --get homelab.voie || true)"
  # Reprise (voie déjà notée) : le nom est celui du dépôt, la question n'est pas reposée.
  if [ -n "$voie" ] && [ -n "$propose" ]; then TEAM="$propose"
  else
    if [ -n "$propose" ]; then printf 'Nom du projet [%s] : ' "$propose"; else printf 'Nom du projet : '; fi
    read -r TEAM || TEAM=""
    TEAM="${TEAM:-$propose}"
  fi
  [[ "$TEAM" =~ ^[a-z][a-z0-9]{1,30}$ ]] ||
    { echo "nom « $TEAM » refusé : minuscules et chiffres, une lettre en tête, 2 à 31 caractères" >&2; exit 2; }
  FICHIER_DEMANDE="$(cd .. && pwd)/demande-$TEAM.yaml"
  case "$voie" in
    guichet) echo "voie déjà choisie pour ce dépôt : le guichet. Reprise." ;;
    admin) echo "voie déjà choisie pour ce dépôt : la demande à l'admin ($FICHIER_DEMANDE). Reprise." ;;
    *)
      printf 'Projet standard (vous seul membre, prod ouverte à tout Internet, ressources d'\''office) ? [O/n] '
      read -r rep || rep=""
      case "$rep" in
        "" | o | O)
          echo "Le guichet ne sert que les comptes GitHub que l'admin a admis sur le homelab."
          printf 'L'\''admin vous a-t-il confirmé que le compte %s est admis ? [o/N] ' "$moi"
          read -r rep || rep=""
          if [ "$rep" != o ] && [ "$rep" != O ]; then
            echo "Envoyez votre compte GitHub ($moi) à l'admin. À sa réponse, relancez ./init.sh : rien n'est écrit d'ici là."
            exit 0
          fi
          voie="guichet" ;;
        n | N)
          printf 'Image de votre app publique (votre code y est lisible) ? [o/N] '
          read -r rep || rep=""
          image=non; if [ "$rep" = o ] || [ "$rep" = O ]; then image=oui; fi
          printf 'Comptes GitHub des autres membres, séparés par des espaces (Entrée : vous seul) : '
          IFS=' ' read -r -a autres || true
          membres="$moi"
          for m in ${autres[@]+"${autres[@]}"}; do
            [[ "$m" =~ $LOGIN_RE ]] || { echo "compte « $m » : lettres, chiffres et tirets. Rien n'est écrit." >&2; exit 2; }
            vrai="$("$GH" api "users/$m" --jq .login 2>/dev/null)" && [[ "$vrai" =~ $LOGIN_RE ]] ||
              { echo "compte GitHub « $m » introuvable : rien n'est écrit" >&2; exit 1; }
            case " $(minuscules "$membres") " in *" $(minuscules "$vrai") "*) ;; *) membres="$membres $vrai" ;; esac
          done
          printf 'Prod ouverte à tout Internet (n : réservée à vos membres, connexion exigée) ? [O/n] '
          read -r rep || rep=""
          prod=oui; if [ "$rep" = n ] || [ "$rep" = N ]; then prod=non; fi
          printf 'Besoins particuliers, en une ligne (Entrée : aucun) : '
          read -r besoins || besoins=""
          # Texte libre : sans caractère de contrôle, borné, écrit entre guillemets doubles échappés.
          besoins="$(printf '%s' "$besoins" | tr -d '[:cntrl:]' | cut -c1-300)"
          besoins="${besoins:-aucun}"; besoins="${besoins//\\/\\\\}"; besoins="${besoins//\"/\\\"}"
          public=non; if [ "$("$GH" api "repos/$depot_q" --jq .private 2>/dev/null || true)" = false ]; then public=oui; fi
          if [ -e "$FICHIER_DEMANDE" ]; then echo "$FICHIER_DEMANDE existe déjà : gardé tel quel (supprimez-le pour le refaire)."
          else
            {
              echo "nom: $TEAM"
              echo "depot: git@github.com:$depot_q.git"
              echo "depot_public: $public"
              echo "image_publique: $image"
              echo "membres:"
              for m in $membres; do echo "  - $m"; done
              echo "prod_ouverte_a_tous: $prod"
              echo "besoins_particuliers: \"$besoins\""
            } >"$FICHIER_DEMANDE"
            echo "demande écrite : $FICHIER_DEMANDE (hors du dépôt : elle ne part dans aucune PR)"
          fi
          voie="admin" ;;
        *) echo "réponse « $rep » : o ou n. Rien n'est écrit." >&2; exit 2 ;;
      esac
      git config homelab.voie "$voie" ;;
  esac
  APP="$TEAM"; AVEC_GH=1; if [ "$voie" = guichet ]; then DEMANDE=1; fi
fi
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
  command -v "$GH" >/dev/null || { echo "gh introuvable : ./demarrer.sh --prerequis l'installe et le connecte (ou https://cli.github.com, puis gh auth login)" >&2; exit 1; }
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
  if [ -z "$courriel" ]; then
    # Poste sans identité git : celle du compte GitHub connecté, réglée dans ce dépôt seulement (ADR-069 § 6).
    # L'adresse est celle que GitHub attribue au compte : elle rattache les commits au compte sans publier d'adresse.
    ident="$("$GH" api user --jq '[(.id | tostring), .login, (.name // "")] | join(";")' 2>/dev/null | tr -d '[:cntrl:]' || true)"
    [[ "$ident" =~ ^([0-9]+)\;([A-Za-z0-9-]+)\;(.*)$ ]] ||
      { echo "git n'a pas d'adresse et le compte connecté à gh est illisible : git config --global user.email <adresse>, puis relancez" >&2; exit 1; }
    courriel="${BASH_REMATCH[1]}+${BASH_REMATCH[2]}@users.noreply.github.com"; nom="${BASH_REMATCH[3]:-${BASH_REMATCH[2]}}"
    git config user.email "$courriel"
    [ -n "$(git config user.name || true)" ] || git config user.name "$nom"
    echo "git n'avait pas d'adresse sur ce poste : réglée pour ce dépôt seulement, d'après votre compte GitHub."
  fi
  echo "dépôt $DEPOT (admin) ; commits au nom de $(git config user.name || echo '?') <$courriel>"
fi
if [ "$DEMANDE" = 1 ]; then
  command -v ssh-keygen >/dev/null || { echo "ssh-keygen introuvable (paquet openssh-client)" >&2; exit 1; }
  # --version, pas « command -v » : un raccourci de mise ou d'asdf sans version réglée existe mais ne tourne pas.
  command -v kubeseal >/dev/null ||
    { echo "kubeseal introuvable : ./demarrer.sh --prerequis l'installe (sans sudo, dans ~/.local/bin), ou https://github.com/bitnami-labs/sealed-secrets/releases ; puis relancez ./init.sh" >&2; exit 1; }
  kubeseal --version </dev/null >/dev/null 2>&1 ||
    { echo "kubeseal est dans le PATH mais ne tourne pas ($(command -v kubeseal)) : ./demarrer.sh --prerequis l'installe (sans sudo, dans ~/.local/bin) ; puis relancez ./init.sh" >&2; exit 1; }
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
  echo "Ensuite : git diff, puis une branche et une PR (guide du kit, « Les mêmes gestes à la main »)."
  exit 0
fi

# Projet ouvert ? Une seule sonde, sans attente. /health de dev est le seul chemin joignable sans connexion (ADR-066
# § 2) : tant que le projet n'est pas ouvert, la plateforme y répond « 404 page not found » ; ouvert, c'est l'app qui
# répond (200, ou son propre 404 : la page d'exemple n'a pas de /health). Tout le reste (injoignable, redirection,
# erreur 5xx) compte pour « pas encore ».
projet_ouvert() {
  local rendu code corps
  rendu="$("$CURL" -s -m 15 -w '\n%{http_code}' "https://$APP.alson-dev.fr/health" 2>/dev/null)" || return 1
  code="${rendu##*$'\n'}"; corps="${rendu%$'\n'*}"
  case "$code" in
    200) return 0 ;;
    404) [ "$(tr -d '[:space:]' <<<"$corps")" != "404pagenotfound" ] ;;
    *) return 1 ;;
  esac
}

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
    if projet_ouvert; then
      echo "votre projet est ouvert : https://$APP.alson-dev.fr répond."
      printf 'Fermer la demande n° %s sur %s ? [o/N] ' "$NUMERO" "$GUICHET"
      read -r rep || rep=""
      if [ "$rep" != o ] && [ "$rep" != O ]; then echo "demande laissée ouverte : relancez la même commande pour la fermer."; ETAT=servie-ouverte
      else
        "$GH" issue close "$NUMERO" --repo "$GUICHET" >/dev/null ||
          { echo "fermeture refusée par GitHub : fermez-la à la main, https://github.com/$GUICHET/issues/$NUMERO" >&2; exit 1; }
        echo "demande n° $NUMERO fermée."; ETAT=servie
      fi
    else
      echo "elle est au guichet (https://$APP.alson-dev.fr ne répond pas encore) : réponse sur la demande en quelques"
      echo "minutes. Ne la modifiez pas et ne la commentez pas : elle serait refusée."
    fi
  elif [ -n "$derniere" ] && [ "$nb_cles" = 2 ]; then
    NUMERO="${derniere%% *}"
    if projet_ouvert; then ETAT=servie
      echo "demande n° $NUMERO close, votre projet est ouvert (https://$APP.alson-dev.fr répond) : rien à faire."
    else ETAT=close
      echo "demande n° $NUMERO close, deux clés en lecture seule sur $DEPOT, et https://$APP.alson-dev.fr ne répond pas."
      echo "Si elle a été refusée (lisez l'issue) : supprimez les clés argocd-dev et argocd-prod dans"
      echo "https://github.com/$DEPOT/settings/keys, puis relancez la même commande pour en déposer une nouvelle."
    fi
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
# État de la PR de personnalisation : OPEN, MERGED ou CLOSED ; vide tant qu'elle n'existe pas.
pr="$("$GH" pr list --repo "$DEPOT" --head "$branche" --state all --json url,state --jq '.[0] // empty | "\(.state) \(.url)"')"
PR_ETAT="${pr%% *}"; url="${pr#* }"
if [ "$PR_ETAT" = MERGED ]; then echo "PR déjà fusionnée : $url"
elif [ "$PR_ETAT" = CLOSED ]; then echo "PR fermée sans être fusionnée : $url. Rouvrez-la sur GitHub, puis fusionnez-la."
elif [ -n "$PR_ETAT" ]; then echo "PR déjà ouverte : $url"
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
    echo "PR ouverte : $url"; PR_ETAT=OPEN
  fi
fi

etape "Reste à faire"
if [ "$DEMANDE" = 1 ]; then
  case "$ETAT" in
    ouverte) echo "  1. La demande n° $NUMERO est au guichet : il la contrôle et ouvre le projet en quelques minutes (réponse sur la demande)." ;;
    servie) echo "  1. La demande n° $NUMERO est servie et close : votre projet est ouvert." ;;
    servie-ouverte) echo "  1. Votre projet est ouvert ; la demande n° $NUMERO reste à fermer (relancez la même commande)." ;;
    close) echo "  1. La demande n° $NUMERO est close sans que le projet réponde : refusée (le motif est sur l'issue), ou pas encore déployée." ;;
    *) echo "  1. Aucune demande déposée : relancez la même commande pour la déposer." ;;
  esac
  # La suite ne liste que ce qui reste : une PR fusionnée, une demande servie et close ne sont plus à faire.
  n=1
  if [ "$PR_ETAT" != MERGED ]; then n=$((n + 1))
    echo "  $n. Fusionner la PR de ce dépôt quand homelab / verifier dit OK : sans elle, votre projet reste vide, même ouvert par l'admin."
  fi
  if [ "$ETAT" != servie ]; then n=$((n + 1))
    echo "  $n. Relancer $([ "$SANS_ARG" = 1 ] && echo "./init.sh" || echo "la même commande") dit où en est la demande, et propose de la fermer quand le projet est ouvert."
  fi
  echo "  $((n + 1)). Image privée : ./init.sh --registre <compte-machine> après le premier run livrer (README, « Livrer votre code »)."
  exit 0
fi
if [ -n "$FICHIER_DEMANDE" ] && [ -f "$FICHIER_DEMANDE" ]; then echo "  1. Envoyez à l'admin le fichier $FICHIER_DEMANDE : c'est votre demande."
else echo "  1. Si ce n'est pas fait : la demande d'arrivée à l'admin (README), avec le nom exact $DEPOT."; fi
[ -n "$CLES" ] || echo "  2. À la réception du message de l'admin : ./init.sh $TEAM $([ "$APP" = "$TEAM" ] || echo "$APP ")--gh --cles <fichier cles-$TEAM.pub>"
echo "  3. Fusionner la PR quand homelab / verifier dit OK, puis attendre le message « c'est ouvert » de l'admin."
echo "  4. Image privée : ./init.sh --registre <compte-machine> après le premier run livrer (README, « Livrer votre code »)."
