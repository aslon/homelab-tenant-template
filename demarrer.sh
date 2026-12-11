#!/usr/bin/env bash
# Démarre un projet du homelab en une ligne (ADR-068 § 2, ADR-069), depuis le dossier où vous rangez vos dépôts :
#   bash <(curl -fsSL https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh)
# Il prépare le poste (macOS ou Linux, Intel ou ARM), demande le nom du projet, crée le dépôt <vous>/<projet>-deploy
# depuis le modèle (gh, privé par défaut), le clone dans le dossier courant et lance ./init.sh, qui pose la suite des
# questions. Un dépôt ou un dossier qui existe déjà n'est jamais touché.
# Préparer le poste : si gh ou kubeseal manque ou ne tourne pas, le script propose de l'installer, et ne le fait
# qu'avec votre accord : version fixée ci-dessous, téléchargée depuis la page des versions de son éditeur sur
# github.com, somme SHA-256 vérifiée, posée dans ~/.local/bin. Ni sudo, ni gestionnaire de paquets, ni écriture dans
# vos fichiers de profil. git, perl et ssh-keygen ne sont pas installés : le script dit comment les obtenir.
# Le poste seul, sans créer de projet (dans un dépôt du modèle : ./demarrer.sh --prerequis) :
#   bash <(curl -fsSL https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh) --prerequis
# Jamais « curl … | bash » : le script lit vos réponses au clavier. Pour le relire d'abord :
#   curl -fsSLo demarrer.sh https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh
#   less demarrer.sh && bash demarrer.sh
# Sans téléchargement : README du modèle, « En deux lignes ».
# DEMARRER_GH, DEMARRER_MODELE : commande à la place de gh, modèle à la place d'aslon/homelab-tenant-template ;
# DEMARRER_SANS_TERMINAL=1 : réponses lues sur l'entrée standard (tests hors ligne).
set -euo pipefail

# Versions installées quand l'outil manque : celles du homelab (.mise.toml, vérifié par tests/gitops/tenant-demarrer.sh).
GH_VERSION=2.105.0
KUBESEAL_VERSION=0.41.2
# somme <archive> : SHA-256 publiée par l'éditeur avec la version (gh_<version>_checksums.txt,
# sealed-secrets_<version>_checksums.txt), recopiée ici : une archive qui n'a pas cette somme n'est jamais ouverte.
somme() {
  case "$1" in
    gh_2.105.0_macOS_arm64.zip) echo 2a5d03103ae444927383b93d9ffd65579a26e2eb900ce1cf11f55258d5319ded ;;
    gh_2.105.0_macOS_amd64.zip) echo 23602cbccbbdc6285a8520745b714cb927ce2ca621779373c2a20cd8e33fda66 ;;
    gh_2.105.0_linux_arm64.tar.gz) echo b1278c75107423d818f1937fd92cafc9e5e9b606631568f68d7fb816f5885a02 ;;
    gh_2.105.0_linux_amd64.tar.gz) echo 79e7ab5db738c48777b696e374f8b428f0647debfb424f44d2f426370407fe2f ;;
    kubeseal-0.41.2-darwin-arm64.tar.gz) echo 4f9ce57bb69c419f1a94e88e0d2d5755b395f7926e34d99bf91bc8e084e27ae4 ;;
    kubeseal-0.41.2-darwin-amd64.tar.gz) echo e0f74cde61699a33c6c3e35ffa0733e7aa6bbcfcd81dab7dbffaa3c98f6764eb ;;
    kubeseal-0.41.2-linux-arm64.tar.gz) echo 8a73c0b252f6c0e8752a7a749da51f55a6e99dc5603e3bd29ed3c00ff9e82db2 ;;
    kubeseal-0.41.2-linux-amd64.tar.gz) echo 666b5db6788ad1dedb56e2d97064e1cc3779aa77bbd6f4b56b62beeb1941ed79 ;;
    *) return 1 ;;
  esac
}

# tourne <commande> : vrai si elle répond à --version. Un raccourci de gestionnaire de versions (mise, asdf) sans
# version réglée existe dans le PATH mais ne tourne pas : « command -v » ne suffit pas.
tourne() { "$1" --version </dev/null >/dev/null 2>&1; }

# archive <outil> : nom de l'archive de l'éditeur pour ce poste ; rien si le poste n'est pas reconnu.
archive() {
  local os arch
  case "$(uname -s)" in Darwin) os=darwin ;; Linux) os=linux ;; *) return 1 ;; esac
  case "$(uname -m)" in x86_64 | amd64) arch=amd64 ;; arm64 | aarch64) arch=arm64 ;; *) return 1 ;; esac
  case "$1:$os" in
    gh:darwin) echo "gh_${GH_VERSION}_macOS_$arch.zip" ;;
    gh:linux) echo "gh_${GH_VERSION}_linux_$arch.tar.gz" ;;
    kubeseal:*) echo "kubeseal-$KUBESEAL_VERSION-$os-$arch.tar.gz" ;;
    *) return 1 ;;
  esac
}

# adresse <outil> <archive> : page des versions de l'éditeur, sur github.com.
adresse() {
  case "$1" in
    gh) echo "https://github.com/cli/cli/releases/download/v$GH_VERSION/$2" ;;
    kubeseal) echo "https://github.com/bitnami-labs/sealed-secrets/releases/download/v$KUBESEAL_VERSION/$2" ;;
  esac
}

empreinte() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# pose <outil> <dossier> : télécharge l'archive, vérifie sa somme, pose le binaire dans le dossier. Tout écart :
# message, rien n'est posé. Le dossier de travail est retiré même sur une interruption (trap de main).
TMP_POSE=""
pose() {
  local outil="$1" bin="$2" nom url attendue lue tmp dans
  nom="$(archive "$outil")" && attendue="$(somme "$nom")" || { echo "pas de $outil prévu pour ce poste" >&2; return 1; }
  url="$(adresse "$outil" "$nom")"
  case "$outil" in gh) dans="${nom%.zip}"; dans="${dans%.tar.gz}/bin/gh" ;; *) dans="$outil" ;; esac
  tmp="$(mktemp -d)" || return 1
  TMP_POSE="$tmp"
  if ! curl -fsSL --proto '=https' --proto-redir '=https' --tlsv1.2 --max-time 600 -o "$tmp/$nom" "$url"; then
    rm -rf "$tmp"; echo "téléchargement impossible : $url" >&2; return 1
  fi
  lue="$(empreinte "$tmp/$nom")" || lue=""
  if [ "$lue" != "$attendue" ]; then
    rm -rf "$tmp"; echo "$nom : somme SHA-256 inattendue (attendue $attendue, lue ${lue:-aucune}) : rien n'est installé" >&2; return 1
  fi
  mkdir "$tmp/x" || { rm -rf "$tmp"; return 1; }
  case "$nom" in
    *.zip) unzip -q "$tmp/$nom" -d "$tmp/x" || { rm -rf "$tmp"; echo "$nom : archive illisible" >&2; return 1; } ;;
    *) tar -xzf "$tmp/$nom" -C "$tmp/x" || { rm -rf "$tmp"; echo "$nom : archive illisible" >&2; return 1; } ;;
  esac
  [ -f "$tmp/x/$dans" ] || { rm -rf "$tmp"; echo "$nom : $dans absent de l'archive" >&2; return 1; }
  mkdir -p "$bin" && rm -f "$bin/.$outil.nouveau" && cp "$tmp/x/$dans" "$bin/.$outil.nouveau" && chmod 755 "$bin/.$outil.nouveau" &&
    mv -f "$bin/.$outil.nouveau" "$bin/$outil" || { rm -rf "$tmp"; echo "écriture de $bin/$outil impossible" >&2; return 1; }
  rm -rf "$tmp"
  tourne "$bin/$outil" || { echo "$bin/$outil est posé mais ne tourne pas sur ce poste" >&2; return 1; }
  echo "$outil installé : $bin/$outil"
}

# Tout le corps est dans main, appelée à la dernière ligne : un téléchargement tronqué ne lance rien.
main() {
  local GH="${DEMARRER_GH:-gh}" MODELE="${DEMARRER_MODELE:-aslon/homelab-tenant-template}"
  local BIN="${HOME:?}/.local/bin" chemin_avant="$PATH"
  local login projet rep visibilite depot dossier seul=0 o cmd a_poser="" devant=0

  case "$#:${1:-}" in
    0:) ;;
    1:--prerequis) seul=1 ;;
    *) echo "demarrer.sh ne prend aucun argument : il pose ses questions (seule option : --prerequis, préparer le poste sans créer de projet)" >&2; exit 2 ;;
  esac
  [ -t 0 ] || [ "${DEMARRER_SANS_TERMINAL:-}" = 1 ] ||
    { echo "demarrer.sh lit vos réponses au clavier : lancez-le par « bash <(curl -fsSL …) », jamais par « curl … | bash »" >&2; exit 2; }

  trap '[ -z "$TMP_POSE" ] || rm -rf "$TMP_POSE"' EXIT
  echo "[1/4] Prérequis"
  tourne git || { echo "git introuvable. macOS : xcode-select --install ; Linux : le paquet git de votre distribution. Puis relancez." >&2; exit 1; }
  for o in perl ssh-keygen; do
    command -v "$o" >/dev/null || { echo "$o introuvable : installez-le par le gestionnaire de paquets de votre poste (paquets perl, openssh-client), puis relancez." >&2; exit 1; }
  done
  # gh et kubeseal : celui du PATH s'il tourne, sinon celui d'un lancement précédent (~/.local/bin), sinon à installer.
  # Un gh du PATH qui tourne est gardé par son chemin complet : un autre gh de ~/.local/bin ne passe pas devant lui.
  if tourne "$GH"; then GH="$(command -v "$GH")"; fi
  for o in gh kubeseal; do
    cmd="$o"; [ "$o" != gh ] || cmd="$GH"
    if tourne "$cmd"; then continue; fi
    if tourne "$BIN/$o"; then devant=1; continue; fi
    a_poser="$a_poser $o"
  done
  if [ -n "$a_poser" ]; then
    echo "Absent de ce poste, ou présent mais ne tourne pas :$a_poser."
    for o in curl tar; do
      command -v "$o" >/dev/null || { echo "$o introuvable : impossible d'installer$a_poser d'ici. gh : https://cli.github.com ; kubeseal : https://github.com/bitnami-labs/sealed-secrets/releases" >&2; exit 1; }
    done
    for o in $a_poser; do
      cmd="$(archive "$o")" && somme "$cmd" >/dev/null ||
        { echo "poste non reconnu ($(uname -s) $(uname -m)) : installez vous-même gh (https://cli.github.com) et kubeseal (https://github.com/bitnami-labs/sealed-secrets/releases), puis relancez." >&2; exit 1; }
      case "$cmd" in *.zip) command -v unzip >/dev/null || { echo "unzip introuvable : impossible d'ouvrir $cmd" >&2; exit 1; } ;; esac
    done
    echo "Le script peut l'installer pour vous, sans sudo :"
    for o in $a_poser; do echo "  $o : $(adresse "$o" "$(archive "$o")")"; done
    echo "Somme SHA-256 de chaque archive vérifiée avant ouverture ; binaire posé dans $BIN (un fichier du même nom y est"
    echo "remplacé). Rien d'autre n'est installé ni modifié."
    printf 'Installer%s ? [o/N] ' "$a_poser"
    read -r rep || rep=""
    if [ "$rep" != o ] && [ "$rep" != O ]; then
      echo "rien n'est installé. À installer vous-même, puis relancez : gh, https://cli.github.com ; kubeseal, https://github.com/bitnami-labs/sealed-secrets/releases"; exit 0
    fi
    for o in $a_poser; do pose "$o" "$BIN" || exit 1; done
    devant=1
  fi
  if [ "$devant" = 1 ]; then
    # ~/.local/bin passe devant pour ce lancement et pour ./init.sh, qui le retrouve seul ensuite.
    export PATH="$BIN:$PATH"
    tourne "$GH" || GH="$BIN/gh"
    case ":$chemin_avant:" in
      *":$BIN:"*) ;;
      *) echo "Pour retrouver ces outils dans vos prochains terminaux, ajoutez à votre profil (~/.zshrc, ~/.bashrc) : export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
    esac
  fi
  if ! "$GH" auth status >/dev/null 2>&1; then
    echo "gh n'est pas connecté à GitHub."
    printf 'Lancer « gh auth login » maintenant, pour le compte que vous donnez à l'\''admin ? [o/N] '
    read -r rep || rep=""
    if [ "$rep" != o ] && [ "$rep" != O ]; then echo "gh n'est pas connecté : gh auth login, puis relancez" >&2; exit 1; fi
    # Connexion menée par gh lui-même (navigateur, git branché sur gh) : le script ne lit ni n'affiche aucun jeton.
    "$GH" auth login --hostname github.com --git-protocol https --scopes workflow ||
      { echo "connexion non aboutie : gh auth login, puis relancez" >&2; exit 1; }
  fi
  login="$("$GH" api user --jq .login 2>/dev/null || true)"
  [[ "$login" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]] || { echo "compte connecté à gh illisible (gh auth status)" >&2; exit 1; }
  [ -n "$(git config user.email || true)" ] ||
    { echo "git ne connaît pas votre adresse (elle signe vos commits) : git config --global user.email <adresse>, et user.name de même, puis relancez" >&2; exit 1; }
  echo "compte GitHub : $login ; git, perl, ssh-keygen, gh et kubeseal en place"
  if [ "$seul" = 1 ]; then echo "Poste prêt. Aucun projet n'est créé (--prerequis)."; exit 0; fi

  echo "[2/4] Votre projet"
  printf 'Nom du projet (minuscules et chiffres, une lettre en tête, 2 à 31 caractères) : '
  read -r projet || projet=""
  [[ "$projet" =~ ^[a-z][a-z0-9]{1,30}$ ]] ||
    { echo "nom « $projet » refusé : minuscules et chiffres, une lettre en tête, 2 à 31 caractères. Rien n'est créé." >&2; exit 2; }
  echo "Un dépôt privé ne peut protéger sa branche main qu'avec GitHub Pro ; un dépôt public le peut avec un compte gratuit."
  printf 'Dépôt privé (Entrée) ou public (p) ? '
  read -r rep || rep=""
  case "$rep" in "") visibilite=private ;; p | P) visibilite=public ;; *) echo "réponse « $rep » : Entrée ou p. Rien n'est créé." >&2; exit 2 ;; esac
  depot="$login/$projet-deploy"; dossier="$projet-deploy"

  echo "[3/4] Dépôt $depot"
  [ ! -e "$dossier" ] || { echo "le dossier $dossier existe déjà ici ($PWD) : rien n'est créé. Pour reprendre : cd $dossier && ./init.sh" >&2; exit 1; }
  if "$GH" repo view "$depot" --json name >/dev/null 2>&1; then
    echo "le dépôt $depot existe déjà : rien n'est créé. Pour reprendre : gh repo clone $depot && cd $dossier && ./init.sh" >&2; exit 1
  fi
  printf 'Créer le dépôt %s https://github.com/%s depuis le modèle, et le cloner dans %s ? [o/N] ' \
    "$([ "$visibilite" = private ] && echo privé || echo public)" "$depot" "$PWD/$dossier"
  read -r rep || rep=""
  if [ "$rep" != o ] && [ "$rep" != O ]; then echo "rien n'est créé."; exit 0; fi
  "$GH" repo create "$depot" --template "$MODELE" "--$visibilite" --clone ||
    { echo "création de $depot refusée par GitHub : lisez le message ci-dessus, rien d'autre n'est fait" >&2; exit 1; }
  [ -x "$dossier/init.sh" ] || { echo "$dossier/init.sh absent après le clonage : attendez une minute, puis cd $dossier && git pull && ./init.sh" >&2; exit 1; }

  echo "[4/4] Initialisation (./init.sh)"
  (cd "$dossier" && ./init.sh)
  echo
  echo "Votre dépôt est dans $PWD/$dossier. Pour la suite : cd $dossier, puis ./init.sh redit où vous en êtes."
}

main "$@"
