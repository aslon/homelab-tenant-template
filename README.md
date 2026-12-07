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
   la fusion automatique des PR « dev: » par **livrer** ; la prod se valide en publiant une version puis en fusionnant
   sa PR), pas de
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

Avant l'étape 5, deux workflows tournent déjà, c'est attendu : **fumee** échoue (la page nginx n'a pas de `/health`,
et l'hôte n'est peut-être pas encore ouvert), et **livrer** tourne aussi (`init.sh` touche `app/`) sans GitHub App :
il échoue à l'ouverture de la PR, ou laisse une PR « dev: » ouverte. Ne la fusionnez pas (image privée), fermez-la :
la première livraison avec l'App la remplacera. Pour ne pas voir **fumee** en rouge d'ici là : variable de dépôt `HOMELAB_FUMEE` = `off`
(**Settings → Secrets and variables → Actions → Variables**), retirée à l'étape 5.

## 4. Passer en production

`deploy/<app>/prod/` est déjà là, avec la même image qu'en dev. La première fois, **demandez la mise en production à
l'admin** : il ouvre votre hôte public et votre namespace de prod. Ensuite, une fusion sur `main` qui touche `prod/`
part en production sans autre geste.

## 5. Votre code : construire et livrer automatiquement

Le dossier `app/` contient une petite app Python (une page, une route `/health`, ses tests, son `Dockerfile`). Le
workflow **livrer** la mène en dev à chaque fusion ; la prod est un geste à part, la publication d'une version
(onglet Actions → livrer, puis → publier) :

```text
PR de code ── tests (workflow tests) ─► fusion
  └─ livrer :  tests ─► build ─► dev ─► fumée dev ─► version proposée          → vert = dev livrée et vérifiée
                        image    PR « dev: »  /health    brouillon de release v1.4.1
                        ghcr.io  fusionnée    « ok sha-… » (numéro +1 sur la correction)
                                 sur checks verts
quand dev vous convient : Releases → le brouillon → numéro à changer si besoin (v1.5.0…) → Publish
  └─ publier : vérification ─► PR « prod: … (v1.4.1) » ─► fumée prod
               image de dev,   vous la relisez et la      relancée dans ce run à la fusion ;
               fumée dev OK    fusionnez = validation     statut « prod » vert, « En prod depuis le … »
```

- **Dev en continu** : chaque fusion de code arrive en dev sans geste. La PR « dev: » est fusionnée par le workflow
  seulement si ses checks sont verts (`homelab / verifier` valide `deploy/` avant qu'Argo CD ne le lise). Le run
  **livrer** s'arrête là : vert, il dit « dev livrée et vérifiée », rien de plus.
- **Tests avant la fusion** : le workflow **tests** joue les tests de l'app sur chaque PR qui touche `app/` (check
  `tests / app`). Ne le rendez pas obligatoire : il ne tourne pas sur les autres PR, qui resteraient bloquées.
- **La prod par version** : une release = un tag Git (`v1.4.1`, nom fixe d'un commit) + une page dans l'onglet
  **Releases** ([détail](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#construire-et-livrer-avec-github-actions)).
  **livrer** tient à jour un **brouillon de release** (onglet **Releases**) qui vise le
  commit vérifié en dev, avec les notes (PR fusionnées depuis la dernière version) et un numéro proposé : dernière
  version + 1 sur la correction (`v1.4.0` → `v1.4.1`), `v1.0.0` la première fois. Changez-le avant de publier si la
  version le mérite : `v1.5.0` pour une fonctionnalité, `v2.0.0` pour une rupture (version sémantique). Tout ce qui
  part en dev n'a pas à partir en prod : publiez quand dev vous convient, une version peut regrouper plusieurs
  fusions. Raccourci : la première ligne du résumé du run **livrer**, « Mettre en prod », ouvre directement le
  formulaire de publication du brouillon (bouton **Publish release** en bas).
- **Publier** le brouillon lance **publier** : il vérifie que l'image de cette version est celle qui tourne en dev et
  a passé sa fumée (sinon la release redevient brouillon, son tag est supprimé, et le run dit pourquoi), puis ouvre la
  PR « prod: <app> sha-… (v1.4.1) », même image, même digest. **La fusionner, c'est valider la prod** ; la trace reste
  dans Git, et `git revert` la défait. En attendant : statut « prod » jaune sur le commit de la version, et « ⏳ Prod :
  à valider » en tête de ses notes ; après la fusion, la fumée prod se relance dans le run **publier**, qui devient
  vert de bout en bout, statut vert et « ✅ En prod depuis le … » ; le résultat de la fumée (réussie ou en échec) est
  aussi commenté sur la PR prod. Le badge **Latest** des Releases (colonne de droite
  du dépôt) suit la prod : il passe à la nouvelle version une fois sa fumée prod réussie, pas à la publication.
  Après un `git revert` ou un **promouvoir**, l'état affiché dans **Releases** (✅, Latest) peut rester sur la version
  défaite : **Deployments → prod** fait foi. Pour une app `access: true`, la fumée prod est sautée et ✅ veut dire
  déployée, pas vérifiée. La version est aussi un second nom de l'image sur ghcr.io (`<app>:v1.4.1`, même digest) ;
  `deploy/` garde `sha-…@digest`.
- Sans `smoke: true` (point 0 de « Première livraison » ci-dessous), dev n'est pas vérifiable : **livrer** ne propose
  aucune version (avertissement « Version non proposée ») ; vérifiez dev, puis **promouvoir**. Un échec (test, check, déploiement,
  fumée) arrête le pipeline au rouge. Si la fumée de dev échoue, la PR « dev: » est déjà fusionnée : dev garde cette
  version ; corrigez par une nouvelle livraison, ou `git revert` de la PR « dev: ».
- **Relancer une livraison** : **Re-run** du run, ou **Actions → livrer → Run workflow**. L'image d'un commit déjà
  poussée est reprise telle quelle (même digest), jamais reconstruite ; si elle est déjà en place, rien n'est
  rouvert. **livrer** se lance depuis `main` seulement, et refuse un run plus ancien que ce qui tourne en dev. Les livraisons passent une à la fois ; une livraison en attente remplacée par une plus récente est annulée
  (run gris, normal : la suivante livre un code plus récent). Même chose pour **publier**.
- **promouvoir** (Actions → Run workflow), hors release : sans version, la PR « prod: » de ce qui est en dev ; avec une
  version publiée (`v1.4.0`), la PR qui la remet en prod (**retour arrière**). **fumee** vérifie `/health` après chaque
  fusion dans `deploy/<app>/dev`, `prod` ou `base`, y compris un changement fait à la main (sauf ce que le run
  **livrer** en cours ou le run **publier** de la version vérifie déjà).
- **Voir où en est chaque environnement** : page d'accueil du dépôt → **Deployments** (colonne de droite) et
  **Releases**. Chaque fumée enregistre un déploiement de l'environnement GitHub `dev` ou `prod`, réussi ou en échec
  (un test sauté compte comme réussi) : version active, historique, lien de l'app et du run. Sous le graphe de chaque
  run, un seul résumé dans l'ordre de lecture : ce qu'il y a à faire (version à publier, PR prod à fusionner), le
  bilan des tests (réussis, sautés, en échec), les fumées avec leurs liens, l'image. La relance de la fumée prod est
  possible 30 jours ; au-delà, **fumee** fait le test dans son propre run. N'ajoutez pas d'approbation obligatoire à
  ces environnements : valider la prod, c'est fusionner sa PR, et une règle bloquerait la fumée.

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
General**), la livraison s'arrête à la PR « dev: » : fermez-la puis rouvrez-la pour lancer la CI, et fusionnez-la.
**fumee** vérifie alors dev, mais aucune version n'est proposée et une release publiée est refusée : la prod passe
seulement par **Actions → promouvoir** (fermez et rouvrez aussi sa PR).

**Première livraison de votre code.**

0. Avant tout, demandez à l'admin `smoke: true` pour votre app (ouvre `/health` de dev seul, sans connexion) : sans
   lui, la fumée de dev est sautée et **livrer** ne propose aucune version (passez alors par **promouvoir** après
   avoir vérifié dev).
1. Changez `app/` (par exemple le message de `main.py`), PR, fusion : le workflow **livrer** tourne (onglet
   Actions) : tests, build, PR « dev: … » fusionnée seule, fumée de dev, puis brouillon de release.
2. La première fois seulement, choisissez la visibilité de l'image, privée à sa création sur ghcr.io. Une image
   contient votre code (en clair pour Python ou Node) :
   - **code public** (dépôt public) : passez-la en publique, votre profil ou organisation → **Packages** → `<app>` →
     **Package settings → Change visibility → Public** ;
   - **sinon, gardez-la privée** (la cible pour du code non public) et donnez au cluster un jeton de lecture scellé :
     [pas à pas](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#image-publique-ou-privée).

   Le workflow **livrer** avertit si l'image est publique, ou privée sans jeton déclaré. Le premier run a tourné
   avec l'image privée : une fois la visibilité réglée (ou le jeton fusionné), relancez-le (**Re-run**) ; l'image
   est reprise, pas reconstruite.
3. Une fois **livrer** vert avec la fumée de dev vérifiée (sinon, regardez Argo CD dev), la page de
   `https://<app>-dev.alson-lab.fr` affiche la nouvelle version.
4. Validé en dev, et la prod ouverte par l'admin (section 4) : lien « Mettre en prod » du résumé de **livrer**, ou
   **Releases** → le brouillon (`v1.0.0` la première fois) → crayon → **Publish release**. Le run **publier**
   ouvre la PR « prod: … (v1.0.0) » : relisez-la et fusionnez-la ; la fumée de prod se relance dans ce run, qui
   devient vert de bout en bout.
5. La fumée attend `ok sha-…` sur `/health` : en dev avec `smoke: true` (point 0), en prod d'office (app publique),
   sautée seulement pour une app protégée par Access. Pour couper **fumee** : variable de dépôt `HOMELAB_FUMEE` =
   `off` (à retirer dès que votre app a son `/health`).

Pour votre propre app : remplacez le contenu de `app/` (le `Dockerfile` construit depuis `app/`, l'image doit écouter
sur le port 8080 et tourner sans root), et adaptez `deploy/<app>/base/app.yaml` (sonde, variables, ressources, puis
retirez la ConfigMap de la page nginx : [déployer votre propre application](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#déployer-votre-propre-application)).

## Au quotidien

| Je veux | Je fais |
|---|---|
| Une nouvelle version en dev | Fusionner un changement de `app/` : **livrer** l'amène en dev (à la main, `newTag` **et** `digest` dans `deploy/<app>/dev/kustomization.yaml`, seulement pour une image construite ailleurs) |
| La même version en prod | **Releases** → publier le brouillon (numéro modifiable), puis fusionner la PR « prod: … (vX.Y.Z) » de **publier** : elle recopie **les mêmes** `newTag` et `digest` dans `prod/` (hors release : **Actions → promouvoir**) |
| Revenir en arrière | `git revert` de la PR, fusion ; ou **Actions → promouvoir** avec une version publiée (`v1.4.0`) |
| Changer la structure (port, variable) | D'abord un patch dans `dev/`, puis dans `base/` une fois validé : `base/` part dans les deux clusters |
| Comprendre un refus | Le message du check ou d'Argo CD, puis la [table des règles](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#les-règles) |

L'image s'écrit toujours avec son **digest** (`nom:tag@sha256:…`) : sans lui, le cluster la refuse. **livrer** les
écrit à votre place ; à la main, seulement pour une image construite ailleurs.

## Pour aller plus loin

- **[Usage courant](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md)** : comment ça marche,
  livrer une version, la livraison automatique (livrer, publier, promouvoir, fumee, Releases, Deployments), la CI, passer en prod, vos accès, `kubectl` en lecture sur dev, secrets (SealedSecret).
- **[Référence](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md)** : règles et messages de
  refus, quotas, réseau, dépannage, et ce que le homelab ne garantit pas (à lire avant d'y mettre quoi que ce soit
  d'important).

Le check `homelab` vient de [aslon/homelab-tenant-kit](https://github.com/aslon/homelab-tenant-kit), épinglé par SHA ;
Dependabot propose chaque nouvelle version. **Vert ne veut pas dire admis** : la CI ne voit ni la compatibilité gVisor
de votre image ni le déchiffrement de vos secrets ; Argo CD reste le juge.
