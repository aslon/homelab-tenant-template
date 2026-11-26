# Dépôt de déploiement d'une équipe du homelab

Ce dépôt décrit **ce qui tourne** pour votre équipe sur le homelab : une page « Bonjour depuis le homelab » en dev,
puis en prod. Argo CD lit `deploy/<app>/dev/` et `deploy/<app>/prod/` sur `main` : une fusion sur `main` **déploie**,
sans autre geste. Votre code applicatif vit ailleurs ; ici, seulement le déploiement.

En 15 minutes : votre page en ligne sur `https://<app>-dev.alson-lab.fr`, chaque PR vérifiée contre les règles réelles
des clusters.

## Avant de commencer

L'admin du homelab vous a remis :

- votre **nom d'équipe** (minuscules et chiffres, par exemple `monequipe`) et le nom de votre **app** ;
- deux **clés de déploiement**, une par cluster ;
- l'accès à `https://argocd-dev.alson-lab.fr` (connexion « Authentik » avec votre compte GitHub).

Sur votre poste : `git`, `bash`, `perl` (présents sur macOS et Linux), et `kubectl` pour vérifier un rendu.

## 1. Créer votre dépôt

1. En haut de cette page : **Use this template → Create a new repository**, nommé `<équipe>-deploy`, public ou privé.
2. Dans le nouveau dépôt : **Settings → Deploy keys → Add deploy key**, une fois par clé reçue, **sans** cocher « Allow
   write access ». Le homelab lit votre dépôt, il n'y écrit jamais.
3. **Settings → Rules → Rulesets** (ou Branches) sur `main` : PR obligatoire, et le check `homelab / verifier` requis
   avant fusion.

## 2. Personnaliser

```bash
git clone git@github.com:<vous>/<équipe>-deploy.git && cd <équipe>-deploy
./init.sh <équipe> <app>        # par exemple : ./init.sh monequipe hello
git diff                        # relisez : noms, namespace <équipe>-<app>, hôtes, workflow
```

`init.sh` remplace `monequipe` et `hello` dans `deploy/` et `.github/`, et ne fait rien d'autre. Vérifiez les rendus :

```bash
kubectl kustomize deploy/<app>/dev     # namespace <équipe>-<app>, hôte <app>-dev.alson-lab.fr
kubectl kustomize deploy/<app>/prod    # même image, hôte <app>.alson-lab.fr
```

## 3. Livrer en dev

```bash
git switch -c premiere-livraison
git add -A && git commit -m "Personnalisation du modèle"
git push -u origin premiere-livraison
```

Ouvrez une PR vers `main`. En une minute environ, le check **homelab** dit `OK <app>/dev` et `OK <app>/prod`, ou
`REFUS … : <message du cluster>`. Fusionnez : dans les minutes qui suivent, `https://<app>-dev.alson-lab.fr` affiche
la page, et Argo CD dev montre `<équipe>-<app>` **Synced** et **Healthy**.

La toute première livraison attend que l'admin ait déclaré votre équipe : il vous prévient.

## 4. Passer en production

`deploy/<app>/prod/` est déjà là, avec la même image qu'en dev. La première fois, **demandez la mise en production à
l'admin** : il ouvre votre hôte public et votre namespace de prod. Ensuite, une fusion sur `main` qui touche `prod/`
part en production sans autre geste.

## Au quotidien

| Je veux | Je fais |
|---|---|
| Une nouvelle version en dev | Changer `newTag` **et** `digest` dans `deploy/<app>/dev/kustomization.yaml`, PR, fusion |
| La même version en prod | PR qui recopie **les mêmes** `newTag` et `digest` dans `prod/` |
| Revenir en arrière | `git revert` de la PR, fusion |
| Changer la structure (port, variable) | D'abord un patch dans `dev/`, puis dans `base/` une fois validé : `base/` part dans les deux clusters |
| Comprendre un refus | Le message du check ou d'Argo CD, puis la table des règles du guide |

L'image s'écrit toujours avec son **digest** (`nom:tag@sha256:…`) : sans lui, le cluster la refuse. Votre CI de
build peut écrire `newTag` et `digest` à votre place.

## Pour aller plus loin

Le **guide des équipes** du homelab (remis par l'admin) détaille les règles, les secrets (SealedSecret), `kubectl` en
lecture sur dev, le dépannage et ce que le homelab ne garantit pas.

Le check `homelab` vient de [aslon/homelab-tenant-kit](https://github.com/aslon/homelab-tenant-kit), épinglé par SHA ;
Dependabot propose chaque nouvelle version. **Vert ne veut pas dire admis** : la CI ne voit ni la compatibilité gVisor
de votre image ni le déchiffrement de vos secrets ; Argo CD reste le juge.
