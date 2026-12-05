#!/usr/bin/env bash
# Ferme les PR de livraison remplacées : toutes les PR ouvertes dont la branche commence par <préfixe>, sauf <branche>,
# avec un commentaire qui renvoie à la nouvelle. Évite qu'une ancienne PR fusionnée après la nouvelle ramène une
# ancienne image. Les branches fermées sont supprimées. Utilise gh (GH_TOKEN).
#   remplacees.sh <préfixe, ex. livraison/hello-dev-> <branche de la nouvelle PR> <URL ou numéro de la nouvelle PR>
set -euo pipefail
prefixe="$1" garder="$2" nouvelle="$3"
gh pr list --state open --base main --limit 100 --json number,headRefName \
  --jq ".[] | select(.headRefName | startswith(\"$prefixe\")) | select(.headRefName != \"$garder\") | .number" |
  while read -r n; do
    gh pr close "$n" --delete-branch --comment "Remplacée par $nouvelle (image plus récente)."
    echo "PR #$n fermée, remplacée par $nouvelle"
  done
