#!/usr/bin/env bash
# Démarre un projet du homelab en une ligne (ADR-068 § 2), depuis le dossier où vous rangez vos dépôts :
#   bash <(curl -fsSL https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh)
# Il demande le nom du projet, crée le dépôt <vous>/<projet>-deploy depuis le modèle (gh, privé par défaut), le clone
# dans le dossier courant et lance ./init.sh, qui pose la suite des questions. Rien d'autre : ni installation, ni
# sudo, ni écriture hors du dossier <projet>-deploy ; un dépôt ou un dossier qui existe déjà n'est jamais touché.
# Jamais « curl … | bash » : le script lit vos réponses au clavier. Pour le relire d'abord :
#   curl -fsSLo demarrer.sh https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh
#   less demarrer.sh && bash demarrer.sh
# Sans téléchargement : README du modèle, « En deux lignes ».
# DEMARRER_GH, DEMARRER_MODELE : commande à la place de gh, modèle à la place d'aslon/homelab-tenant-template ;
# DEMARRER_SANS_TERMINAL=1 : réponses lues sur l'entrée standard (tests hors ligne).
set -euo pipefail

# Tout le corps est dans main, appelée à la dernière ligne : un téléchargement tronqué ne lance rien.
main() {
  local GH="${DEMARRER_GH:-gh}" MODELE="${DEMARRER_MODELE:-aslon/homelab-tenant-template}"
  local login projet rep visibilite depot dossier

  [ $# -eq 0 ] || { echo "demarrer.sh ne prend aucun argument : il pose ses questions" >&2; exit 2; }
  [ -t 0 ] || [ "${DEMARRER_SANS_TERMINAL:-}" = 1 ] ||
    { echo "demarrer.sh lit vos réponses au clavier : lancez-le par « bash <(curl -fsSL …) », jamais par « curl … | bash »" >&2; exit 2; }

  echo "[1/4] Prérequis"
  command -v git >/dev/null || { echo "git introuvable" >&2; exit 1; }
  command -v "$GH" >/dev/null || { echo "gh introuvable : https://cli.github.com, puis gh auth login" >&2; exit 1; }
  "$GH" auth status >/dev/null 2>&1 || { echo "gh n'est pas connecté : gh auth login" >&2; exit 1; }
  login="$("$GH" api user --jq .login 2>/dev/null || true)"
  [[ "$login" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]] || { echo "compte connecté à gh illisible (gh auth status)" >&2; exit 1; }
  echo "compte GitHub : $login"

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
