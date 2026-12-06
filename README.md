# Dépôt de déploiement d'une équipe du homelab

Ce dépôt décrit **ce qui tourne** pour votre équipe sur le homelab : une page « Bonjour depuis le homelab » en dev,
puis en prod. Argo CD lit `deploy/<app>/dev/` et `deploy/<app>/prod/` sur `main` : une fusion sur `main` **déploie**,
sans autre geste. Pour la prise en main, `app/` contient aussi une petite app et sa chaîne de build (étape 5).

En 15 minutes : votre page en ligne sur `https://<app>-dev.alson-lab.fr`, chaque PR vérifiée contre les règles réelles
des clusters.

> **Dev et prod sont deux dossiers, pas deux branches.** Tout est sur `main`. Le cluster dev lit `deploy/<app>/dev/`,
> le cluster prod lit `deploy/<app>/prod/`, et les deux lisent `deploy/<app>/base/`. Pour livrer, une PR change
> l'image dans `dev/`, puis, la version validée, une autre PR recopie la même image dans `prod/`. Chaque fusion
> déploie. Une branche sert seulement à préparer une PR : elle n'est jamais déployée, et il n'y a ni branche `dev`
> ni branche `prod`.

**Lisez d'abord la [vue d'ensemble](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md)**
(5 minutes) : à quoi sert le homelab, dev et prod, la sécurité, vos données, et les prérequis.

## Avant de commencer

L'admin du homelab vous a remis :

- votre **nom d'équipe** (minuscules et chiffres, par exemple `monequipe`) et le nom de votre **app** ;
- deux **clés de déploiement**, une par cluster ;
- l'accès à `https://argocd-dev.alson-lab.fr` (connexion « Authentik » avec votre compte GitHub).

Sur votre poste : `git`, `bash`, `perl` (présents sur macOS et Linux), et `kubectl` pour vérifier un rendu.

Pour remplacer l'exemple par **votre** app, son image doit :

- tourner **sans root** et écouter sur un **port supérieur à 1024** (les images « unprivileged » le font déjà) ;
- être construite pour `linux/amd64` et publiée sur `ghcr.io`, `docker.io`, `quay.io`, `registry.k8s.io` ou
  `rg.fr-par.scw.cloud` ;
- être désignée par son **digest** (`sha256:…`), que votre CI affiche à la poussée ;
- être **publique** pour ce premier essai : elle contient votre code (en clair pour Python ou Node) ; une image
  privée demande un jeton scellé (guide d'usage du kit, « Image publique ou privée »).

## 1. Créer votre dépôt

1. En haut de cette page : **Use this template → Create a new repository**, nommé `<équipe>-deploy`.
   **Public**, ou **privé seulement sur un compte ou une organisation dont le plan applique les règles de branche**
   (GitHub Pro, Team ou Enterprise) : sur GitHub Free, un dépôt privé accepte les règles mais ne les fait pas
   respecter, et rien n'empêcherait une fusion sans PR ni check de partir en production.
2. Dans le nouveau dépôt : **Settings → Deploy keys → Add deploy key**, une fois par clé reçue, **sans** cocher « Allow
   write access ». Le homelab lit votre dépôt, il n'y écrit jamais.
3. **Settings → Rules → Rulesets** sur `main` : PR obligatoire **sans approbation obligatoire** (elle bloquerait
   la fusion automatique des PR « dev: » par **livrer** ; la prod se valide en fusionnant sa PR), pas de
   suppression ni de force-push. Le check de la CI s'ajoute à l'étape 3, une fois qu'il a tourné une première fois.

## 2. Personnaliser

```bash
git clone git@github.com:<vous>/<équipe>-deploy.git && cd <équipe>-deploy
./init.sh <équipe> <app>        # par exemple : ./init.sh monequipe hello
git diff                        # relisez : noms, namespace <équipe>-<app>, hôtes, workflow
```

`init.sh` remplace `monequipe` et `hello` dans `deploy/`, `app/` et `.github/`, et ne fait rien d'autre. Vérifiez les rendus :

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

Ouvrez une PR vers `main`. En moins d'une minute, le check **homelab / verifier** dit `OK <app>/dev` et
`OK <app>/prod`, ou `REFUS … : <message du cluster>`.

Le check a maintenant tourné une fois : rendez-le obligatoire. **Settings → Rules → Rulesets**, règle de `main` :
« Require status checks to pass », ajoutez `homelab / verifier` (le nom exact affiché sous la PR). Ensuite seulement,
fusionnez : dans les minutes qui suivent, `https://<app>-dev.alson-lab.fr` affiche
la page, et Argo CD dev montre `<équipe>-<app>` **Synced** et **Healthy**.

La toute première livraison attend que l'admin ait déclaré votre équipe : il vous prévient.

Avant l'étape 5, deux workflows tournent déjà et échouent, c'est attendu : **fumee** (la page nginx n'a pas de
`/health`, et l'hôte n'est peut-être pas encore ouvert) et **livrer** si cette fusion touche `app/` (la GitHub App
n'existe pas encore). Pour ne pas voir **fumee** en rouge d'ici là : variable de dépôt `HOMELAB_FUMEE` = `off`
(**Settings → Secrets and variables → Actions → Variables**), retirée à l'étape 5.

## 4. Passer en production

`deploy/<app>/prod/` est déjà là, avec la même image qu'en dev. La première fois, **demandez la mise en production à
l'admin** : il ouvre votre hôte public et votre namespace de prod. Ensuite, une fusion sur `main` qui touche `prod/`
part en production sans autre geste.

## 5. Votre code : construire et livrer automatiquement

Le dossier `app/` contient une petite app Python (une page, une route `/health`, ses tests, son `Dockerfile`). Le
workflow **livrer** la mène jusqu'à la porte de la prod, en un seul pipeline (onglet Actions → livrer) :

```text
PR de code ── tests (workflow tests) ─► fusion
  └─ livrer :  tests ─► build ──► dev ──► fumée dev ──► PR « prod: » ──► fumée prod
                        image     PR « dev: »  /health répond   ouverte         (en attente)
                        ghcr.io   fusionnée dès  « ok sha-… »      │                ▲
                                  que les checks                   └─ vous la relisez et la fusionnez : c'est la
                                  sont verts                          validation de la prod ─► prod, et la fumée prod
                                                                      se relance dans ce même run
```

- **Dev en continu** : chaque fusion de code arrive en dev sans geste. La PR « dev: » est fusionnée par le workflow
  seulement si ses checks sont verts (`homelab / verifier` valide `deploy/` avant qu'Argo CD ne le lise).
- **Tests avant la fusion** : le workflow **tests** joue les tests de l'app sur chaque PR qui touche `app/` (check
  `tests / app`). Ne le rendez pas obligatoire : il ne tourne pas sur les autres PR, qui resteraient bloquées.
- **Prod sur validation** : la PR « prod: » (même image, même digest) n'est ouverte que si la fumée de dev a
  **vérifié** la nouvelle version. Sans `smoke: true` (étape 5 ci-dessous), dev n'est pas vérifiable : **livrer**
  s'arrête après la dev avec l'avertissement « Prod non proposée » ; vérifiez dev, puis **promouvoir**. La fusionner,
  c'est valider ; la trace reste dans Git (qui, quand, quel diff), et `git revert` la défait.
- Un échec (test, check, déploiement, fumée) arrête le pipeline au rouge : rien n'est proposé pour la prod. Si la
  fumée de dev échoue, la PR « dev: » est déjà fusionnée : dev garde cette version ; corrigez par une nouvelle
  livraison, ou `git revert` de la PR « dev: ».
- **Relancer une livraison** : **Re-run** du run, ou **Actions → livrer → Run workflow**. L'image d'un commit déjà
  poussée est reprise telle quelle (même digest), jamais reconstruite ; si elle est déjà en place, rien n'est
  rouvert. Les livraisons passent une à la fois, dans l'ordre des fusions.
- **promouvoir** (Actions → Run workflow) ouvre à la main la PR « prod: » de ce qui est en dev ; **fumee** vérifie
  `/health` après chaque fusion dans `deploy/<app>/dev`, `prod` ou `base`, y compris un changement fait à la main
  (pas les PR « dev: » de **livrer**, déjà vérifiées par lui).
- **Voir où en est chaque environnement** : page d'accueil du dépôt → **Deployments** (colonne de droite). Chaque
  fumée y enregistre un déploiement de l'environnement GitHub `dev` ou `prod`, réussi ou en échec (un test sauté
  compte comme réussi) : version active, historique, lien de l'app et du run. Le graphe d'un run (Actions → livrer)
  montre toute la livraison, avec dessous le bilan des tests (réussis, sautés, en échec) et les liens de dev et prod : « fumée prod » y reste sautée jusqu'à la fusion de la PR prod, puis **fumee** la relance
  dans ce même run (tentative 2, possible 30 jours ; au-delà, **fumee** fait le test dans son propre run). N'ajoutez pas
  d'approbation obligatoire à ces environnements : valider la prod, c'est fusionner sa PR, et une règle bloquerait
  la fumée.

> **Simplification pour la prise en main, pas la cible.** Ici le code et le déploiement partagent un dépôt. En cible,
> le code vit dans son propre dépôt, avec `app/` et `livrer.yml`, et ouvre ses PR sur ce dépôt-ci (même GitHub
> App, installée sur les deux) : un commit de code ne touche alors jamais à l'état voulu des clusters. Voir le
> [guide d'usage](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#construire-et-livrer-avec-github-actions).

**Une fois, la GitHub App.** Les PR doivent être ouvertes par une GitHub App : GitHub ne lance aucune CI sur une PR
ouverte par le jeton par défaut des workflows, et le check `homelab / verifier` ne tournerait pas.

1. **Settings → Developer settings → GitHub Apps → New GitHub App**, sur le compte ou l'organisation qui possède ce
   dépôt : nom `<équipe>-livraison` (unique sur GitHub, ajoutez un suffixe si besoin), Homepage URL = l'adresse de ce
   dépôt, **Webhook : décochez « Active »**. Permissions du dépôt : **Contents** et **Pull requests** en « Read and
   write », rien d'autre. « Only on this account ». Créez.
2. Notez le **Client ID** (`Iv23…`, page General), puis **Credentials → Key pairs → New key** : le fichier
   `<équipe>-livraison.<date>.private-key.pem` se télécharge **une seule fois** (GitHub n'en garde que la partie publique). Perdu ?
   Créez-en une autre et supprimez l'ancienne.
3. **Install App** → votre compte ou organisation → **Install** → « Only select repositories » → ce dépôt. Sans
   installation, **livrer** échoue à l'étape « Jeton de la GitHub App » avec `Not Found`.
4. Dans ce dépôt, **Settings → Secrets and variables → Actions** : variable `HOMELAB_APP_CLIENT_ID` (le Client ID),
   secret `HOMELAB_APP_PRIVATE_KEY` (tout le contenu du `.pem`), par exemple
   `gh secret set HOMELAB_APP_PRIVATE_KEY < ~/Downloads/<équipe>-livraison.<date>.private-key.pem`. Puis supprimez le `.pem`.

Sans App (avec « Allow GitHub Actions to create and approve pull requests » coché dans **Settings → Actions →
General**), **livrer** ouvre la PR « dev: » et s'arrête là : GitHub n'y lance pas la CI. Fermez puis rouvrez-la,
fusionnez-la, puis **Actions → promouvoir** pour la prod (sa PR, sans CI non plus : fermez et rouvrez-la aussi).

**Première livraison de votre code.**

1. Changez `app/` (par exemple le message de `main.py`), PR, fusion : le workflow **livrer** tourne (onglet
   Actions) : build, PR « dev: … » fusionnée seule, fumée de dev, puis PR « prod: … ».
2. La première fois seulement, choisissez la visibilité de l'image, privée à sa création sur ghcr.io. Une image
   contient votre code (en clair pour Python ou Node) :
   - **code public** (dépôt public) : passez-la en publique, votre profil ou organisation → **Packages** → `<app>` →
     **Package settings → Change visibility → Public** ;
   - **sinon, gardez-la privée** (la cible pour du code non public) et donnez au cluster un jeton de lecture scellé :
     [pas à pas](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#image-publique-ou-privée).

   Le workflow **livrer** avertit si l'image est publique, ou privée sans jeton déclaré. Le premier run a tourné
   avec l'image privée : une fois la visibilité réglée (ou le jeton fusionné), relancez-le (**Re-run**) ; l'image
   est reprise, pas reconstruite.
3. Une fois **livrer** vert, la page de `https://<app>-dev.alson-lab.fr` affiche la nouvelle version.
4. Validé en dev : relisez et fusionnez la PR « prod: … » ; la fumée de prod se relance dans le run **livrer**, qui
   devient vert de bout en bout.
5. La fumée attend `ok sha-…` sur `/health`. En prod (app publique), elle tourne d'office. En dev, demandez à
   l'admin `smoke: true` pour votre app (ouvre `/health` seul, sans connexion) ; sans cela, la fumée de dev est
   sautée et **livrer** ne propose pas la prod (passez par **promouvoir** après avoir vérifié dev). En prod, elle
   n'est sautée que pour une app protégée par Access. Pour couper **fumee** : variable de dépôt `HOMELAB_FUMEE` =
   `off` (à retirer dès que votre app a son `/health`).

Pour votre propre app : remplacez le contenu de `app/` (le `Dockerfile` construit depuis `app/`, l'image doit écouter
sur le port 8080 et tourner sans root), et adaptez `deploy/<app>/base/app.yaml` (sonde, variables, ressources, puis
retirez la ConfigMap de la page nginx : [déployer votre propre application](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#déployer-votre-propre-application)).

## Au quotidien

| Je veux | Je fais |
|---|---|
| Une nouvelle version en dev | Fusionner un changement de `app/` : **livrer** l'amène en dev (à la main, `newTag` **et** `digest` dans `deploy/<app>/dev/kustomization.yaml`, seulement pour une image construite ailleurs) |
| La même version en prod | Fusionner la PR « prod: … » ouverte par **livrer** (ou **Actions → promouvoir → Run workflow**) : elle recopie **les mêmes** `newTag` et `digest` dans `prod/` |
| Revenir en arrière | `git revert` de la PR, fusion |
| Changer la structure (port, variable) | D'abord un patch dans `dev/`, puis dans `base/` une fois validé : `base/` part dans les deux clusters |
| Comprendre un refus | Le message du check ou d'Argo CD, puis la [table des règles](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#les-règles) |

L'image s'écrit toujours avec son **digest** (`nom:tag@sha256:…`) : sans lui, le cluster la refuse. **livrer** les
écrit à votre place ; à la main, seulement pour une image construite ailleurs.

## Pour aller plus loin

- **[Usage courant](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md)** : comment ça marche,
  livrer une version, la livraison automatique (livrer, promouvoir, fumee, Deployments), la CI, passer en prod, vos accès, `kubectl` en lecture sur dev, secrets (SealedSecret).
- **[Référence](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md)** : règles et messages de
  refus, quotas, réseau, dépannage, et ce que le homelab ne garantit pas (à lire avant d'y mettre quoi que ce soit
  d'important).

Le check `homelab` vient de [aslon/homelab-tenant-kit](https://github.com/aslon/homelab-tenant-kit), épinglé par SHA ;
Dependabot propose chaque nouvelle version. **Vert ne veut pas dire admis** : la CI ne voit ni la compatibilité gVisor
de votre image ni le déchiffrement de vos secrets ; Argo CD reste le juge.
