# Dépôt de déploiement d'un projet du homelab

Ce dépôt décrit **ce qui tourne** pour votre projet sur le homelab. Vous le copiez, vous le personnalisez, et une page
d'exemple est en ligne.

Il contient aussi une **petite app d'exemple** (dossier `app/`) qui parcourt toute la chaîne : tests, construction de
l'image, livraison en dev, version, mise en production. Vous faites le chemin complet une fois avec elle, sans rien
écrire, puis vous la remplacez par la vôtre.

Trois jalons, dans l'ordre :

1. **La page d'exemple en dev** (étapes 1 à 3), sur `https://<projet>-dev.alson-lab.fr`.
2. **L'app d'exemple livrée en dev toute seule**, à chaque fusion (étapes 4 et 5).
3. **La production** (étape 6), sur `https://<projet>.alson-lab.fr`.

Comptez une demi-heure pour le premier jalon, hors attente de l'admin.

Tout n'est pas obligatoire. Ce que vous risquez en sautant un geste :

| Geste | | Sans lui |
|---|---|---|
| Étapes 1 à 3 : dépôt, clés, `init.sh`, première PR | **Obligatoire** | Rien n'est déployé |
| Étape 3 : protéger `main` (avec un compte GitHub gratuit : sur un dépôt public seulement) | **Recommandé** | Une poussée ou une fusion sans relecture ni vérification part en production |
| Étape 4 : visibilité de l'image | **Obligatoire** pour livrer votre code | Le cluster ne peut pas télécharger l'image |
| Étape 4 : GitHub App | **Recommandé** | Chaque PR de livraison est à rouvrir et à fusionner à la main |
| Étape 6 : production | Quand vous êtes prêts | Votre app reste en dev, visible de vos membres seulement |
| `kubectl` sur votre poste | Facultatif | Rien : le check de la PR fait la même vérification |

> **Fusionner sur `main`, c'est déployer.** Dev et prod sont deux dossiers, pas deux branches : le cluster dev lit
> `deploy/<projet>/dev/`, le cluster prod lit `deploy/<projet>/prod/`. Une branche sert seulement à préparer une PR.

**Lisez d'abord la [vue d'ensemble](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md)**
(5 minutes). Un mot inconnu ? Voir le
[glossaire](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md#glossaire).

## Avant de commencer

**Envoyez cette demande à l'admin du homelab**, par message : copiez le bloc, remplacez les valeurs d'exemple.

```yaml
nom: monprojet                # le nom de votre projet et de son app : minuscules et chiffres, sans tiret
depot: git@github.com:<vous>/monprojet-deploy.git   # <projet>-deploy ; vous le créez à l'étape 1
depot_public: oui             # non = dépôt privé (voir l'étape 1 avant de choisir)
image_publique: oui           # non = image privée (étape 4)
membres:                      # le compte GitHub de chaque membre
  - alice
prod_ouverte_a_tous: oui      # non = réservée à vos membres, connexion exigée
besoins_particuliers: aucun   # sinon, décrivez-les (voir le tableau)
```

Chaque app dispose d'office de ceci, en dev comme en prod :

| | D'office |
|---|---|
| Processeur | 2 cœurs réservés, 4 au maximum |
| Mémoire | 2 Gi réservés, 4 Gi au maximum |
| Conteneurs (pods) | 20 |
| Stockage | 5 volumes de 10 Gi au plus, 20 Gi en tout |
| Sorties vers Internet | ports 80 et 443 |
| Images | `docker.io`, `ghcr.io`, `quay.io`, `registry.k8s.io`, `rg.fr-par.scw.cloud` |

L'app d'exemple n'en utilise qu'une fraction. S'il vous faut plus, ou autre chose, écrivez-le dans
`besoins_particuliers` : l'admin vous répond avant de créer le projet.

**Vous recevez :**

- deux **clés de déploiement**, une par cluster (étape 1) ;
- deux certificats, `sealing-dev.pem` et `sealing-prod.pem` : gardez-les, ils serviront à chiffrer vos secrets ;
- vos adresses : `https://<projet>-dev.alson-lab.fr` (dev), `https://<projet>.alson-lab.fr` (prod) et
  `https://argocd-dev.alson-lab.fr` ;
- un fichier `homelab-dev-<projet>.yaml`, facultatif : il sert à lire l'état de vos apps de dev en ligne de commande.

**C'est la seule demande à faire.** L'admin ouvre dev et la prod en une fois, avec le test automatique de dev.
Ensuite, vous êtes autonomes.

**Une autre app ?** Un projet, c'est un dépôt et une app. Refaites une demande : même formulaire, mêmes membres,
un autre nom, et un nouveau dépôt créé depuis ce modèle.

Sur votre poste : `git`, `bash` et `perl` (présents sur macOS et Linux).

## 1. Créer votre dépôt

1. **Créer le dépôt.** En haut de cette page : **Use this template → Create a new repository**. Nom :
   `<projet>-deploy`. Visibilité : **Public**.

   Un dépôt **public** applique la protection de `main` (étape 3), même avec un compte GitHub gratuit. Un dépôt
   **privé** ne l'applique qu'avec un plan payant (Pro, Team ou Enterprise) : en gratuit, il accepte la règle mais
   ne la fait pas respecter, et une fusion sans PR ni vérification partirait en production.
2. **Donner au homelab le droit de lire le dépôt.** Dans le nouveau dépôt : **Settings → Deploy keys → Add deploy
   key**. Collez la première clé reçue, laissez « Allow write access » **décoché**, validez. Recommencez avec la
   seconde.

Résultat : deux clés en lecture seule dans **Deploy keys**. Le homelab lit votre dépôt, il n'y écrit jamais.

## 2. Personnaliser

```bash
git clone git@github.com:<vous>/<projet>-deploy.git && cd <projet>-deploy
./init.sh <projet>              # par exemple : ./init.sh monprojet
git diff                        # relisez : vos noms et vos adresses ont remplacé ceux de l'exemple
```

`init.sh` remplace `monprojet` et `hello` par le nom de votre projet dans `deploy/`, `app/` et `.github/`, et ne
fait rien d'autre. Il finit par « Personnalisé pour le projet … ».

Facultatif, si vous avez `kubectl` : `kubectl kustomize deploy/<projet>/dev` affiche ce qui sera déployé. Le check de
l'étape 3 fait la même vérification.

## 3. Première PR : la page d'exemple en dev

```bash
git switch -c premiere-livraison
git add -A && git commit -m "Personnalisation du modèle"
git push -u origin premiere-livraison
```

1. **Ouvrez une PR** vers `main`. En moins d'une minute, le check **homelab / verifier** dit `OK <projet>/dev` et
   `OK <projet>/prod`. S'il dit `REFUS … : <message>`, voir la
   [table des règles](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#les-règles).
2. **Protégez `main`, une fois, avant de fusionner** (recommandé). `main` est ce qui tourne : cette règle est votre
   seul contrôle avant la production. Le homelab ne l'exige pas et ne la vérifie pas : sans elle, tout continue de
   marcher, mais rien n'arrête une erreur.

   **Avec un compte GitHub gratuit, cette protection ne fonctionne que sur un dépôt public.** Sur un dépôt privé,
   il faut un plan payant (Pro, Team ou Enterprise) : sinon GitHub enregistre la règle sans l'appliquer.

   **Settings → Rules → Rulesets → New ruleset → New branch ruleset**, puis :

   | Réglage | Valeur |
   |---|---|
   | Ruleset name | `main` |
   | Enforcement status | **Active** |
   | Target branches | **Add target → Include default branch** |
   | Restrict deletions | coché |
   | Block force pushes | coché |
   | Require a pull request before merging | coché ; **Required approvals** : 0 |
   | Require status checks to pass | coché ; **Add checks** : cherchez `homelab`, choisissez `homelab / verifier` (le nom exact affiché sous la PR) |

   Puis **Create**. Ne cochez rien d'autre : une approbation obligatoire, « Require branches to be up to date » ou
   le check `tests / app` rendu obligatoire bloqueraient les livraisons automatiques de l'étape 5.

   Vérifier : `gh api repos/<vous>/<projet>-deploy/rules/branches/main` liste les règles ; `[]` veut dire aucune.
3. **Fusionnez la PR.**
4. **Attendez le message de l'admin** : il déclare votre projet de son côté. Avant ce message, ni la page ni Argo CD
   ne s'ouvrent : c'est normal.
5. **Ouvrez `https://<projet>-dev.alson-lab.fr`.** La première fois :
   - l'écran Cloudflare Access propose deux boutons : choisissez **Authentik** (« Google » est réservé aux admins) ;
   - connectez-vous avec le compte **GitHub** que vous avez donné à l'admin ;
   - Authentik vous fait enregistrer un second facteur : une application de codes, ou Touch ID, Windows Hello, une
     clé de sécurité.

   Détail et conseils : [vos accès](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#vos-accès).

Résultat : la page « Bonjour depuis le homelab » s'affiche. Sur `https://argocd-dev.alson-lab.fr` (bouton « Log in via
Authentik », même connexion une seconde fois), votre app `<projet>-<projet>` est **Synced** (à jour avec `main`) et
**Healthy** (elle tourne).

**Pas de page dix minutes après le message de l'admin ?** Cherchez votre message d'erreur dans le
[dépannage](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#dépannage) : « That account does
not have access », « Could not resolve host », `ComparisonError`.

**Deux croix rouges dans l'onglet Actions : c'est normal à ce stade.** Votre page est en ligne. Ces deux workflows
servent à livrer votre code, et ne sont pas encore réglés :

| Workflow en rouge | Pourquoi | Que faire |
|---|---|---|
| **fumee** | Il interroge une adresse `/health` que la page d'exemple n'a pas | Rien : il passe au vert à l'étape 5 |
| **livrer** | Il lui manque la GitHub App de l'étape 4 | Rien. S'il a laissé une PR « dev: … » ouverte, fermez-la sans la fusionner |

GitHub peut vous envoyer un courriel pour chacun de ces échecs : ignorez-les.

**Jalon : la page d'exemple est en dev.**

## 4. Préparer la livraison automatique (une fois)

Le dossier `app/` contient une petite app Python : une page, une adresse `/health`, ses tests, son `Dockerfile`. À
partir d'ici, le workflow **livrer** la construit et la met en dev à chaque fusion. Deux réglages, une seule fois.

L'admin a déjà activé le test automatique de dev (`smoke: true`) : **livrer** peut vérifier que dev répond, sans
connexion.

### La visibilité de l'image

**Obligatoire.** Le run **livrer** de l'étape 3 a déjà construit une première image. Elle est **privée** à sa
création : le cluster ne peut pas la télécharger. Une image contient votre code (en clair pour Python ou Node). Choisissez :

- **code public** (dépôt public) : votre profil ou organisation → **Packages** → `<projet>` → **Package settings →
  Change visibility → Public** ;
- **code non public** : gardez-la privée et donnez au cluster un jeton de lecture scellé
  ([pas à pas](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#image-publique-ou-privée)).

Le paquet `<projet>` n'apparaît pas encore dans **Packages** ? Faites ce réglage après le premier run **livrer** de
l'étape 5, puis relancez ce run (**Re-run all jobs**).

### La GitHub App

**Recommandé.** Avec une GitHub App, les PR de livraison s'ouvrent et se fusionnent toutes seules. Sans elle, GitHub
ne lance aucune vérification sur une PR ouverte par le jeton par défaut des workflows : le check
`homelab / verifier` ne tourne pas, et chaque livraison s'arrête là.

1. **Settings → Developer settings → GitHub Apps → New GitHub App**, sur le compte ou l'organisation qui possède ce
   dépôt : nom `<projet>-livraison` (unique sur GitHub, ajoutez un suffixe si besoin), Homepage URL = l'adresse de ce
   dépôt, **Webhook : décochez « Active »**. Permissions du dépôt : **Contents** et **Pull requests** en « Read and
   write », rien d'autre. « Only on this account ». Créez.
2. Notez le **Client ID** (`Iv23…`, page General), puis **Credentials → Key pairs → New key** : le fichier
   `<projet>-livraison.<date>.private-key.pem` se télécharge **une seule fois** (GitHub n'en garde que la partie
   publique). Perdu ? Créez-en une autre et supprimez l'ancienne.
3. **Install App** → votre compte ou organisation → **Install** → « Only select repositories » → ce dépôt. Sans
   installation, **livrer** échoue à l'étape « Jeton de la GitHub App » avec `Not Found`.
4. Dans ce dépôt, **Settings → Secrets and variables → Actions** : variable `HOMELAB_APP_CLIENT_ID` (le Client ID),
   secret `HOMELAB_APP_PRIVATE_KEY` (tout le contenu du `.pem`), par exemple
   `gh secret set HOMELAB_APP_PRIVATE_KEY < ~/Downloads/<projet>-livraison.<date>.private-key.pem`. Puis supprimez
   le `.pem`.

Sans App, la livraison reste possible : vous fermez puis rouvrez chaque PR de livraison pour lancer sa
vérification, vous la fusionnez, et la prod passe par **Actions → promouvoir**
([détail](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#construire-et-livrer-avec-github-actions)).

## 5. Première livraison de votre code

1. Changez `app/` (par exemple le message de `app/main.py`), ouvrez une PR, fusionnez-la.
2. Onglet **Actions** : le run **livrer** enchaîne les tests, la construction de l'image, une PR « dev: … » fusionnée
   toute seule, la vérification de dev, puis la proposition d'une version. Comptez 5 à 10 minutes.
3. Run vert : `https://<projet>-dev.alson-lab.fr` affiche votre changement.

Run rouge ? Ouvrez-le, lisez l'étape en échec, puis cherchez son message dans le
[dépannage](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#dépannage) (lignes « livrer : … »).
Une fois la cause corrigée : **Re-run all jobs**.

**Jalon : votre code arrive en dev tout seul, à chaque fusion.**

## 6. Mettre en production

Votre adresse de prod, `https://<projet>.alson-lab.fr`, est ouverte depuis votre arrivée : rien à demander. Elle
affiche la page d'exemple tant que vous n'avez publié aucune version.

Chaque fois que dev vous convient :

1. Ouvrez le dernier run **livrer** vert. En haut de son résumé, suivez le lien **Mettre en prod** : le formulaire de
   la version s'ouvre, avec un numéro proposé (`v1.0.0` la première fois).
2. En bas du formulaire : **Publish release**.
3. Le workflow **publier** ouvre une PR « prod: … (v1.0.0) ». Relisez-la et fusionnez-la : **c'est votre validation
   de la prod**.
4. Quelques minutes plus tard, un commentaire sur cette PR confirme : « ✅ v1.0.0 est en prod, vérifiée ».

En prod, votre app est **ouverte à tout Internet** : elle porte sa propre authentification, sauf si vous avez demandé
à l'admin de la protéger.

**Jalon : vous êtes en prod.**

## Au quotidien

À chaque changement de code, la même chaîne :

<p align="center"><img src="https://raw.githubusercontent.com/aslon/homelab-tenant-kit/main/docs/images/version.svg" alt="Vous : PR de code, tests, fusion. Automatique (livrer) : tests, build, PR dev fusionnée sur checks verts, fumée de dev, brouillon de version. Vous : publier la version, lien « Mettre en prod » (numéro modifiable). Automatique (publier) : vérification, PR prod avec la même image. Vous : la fusionner = valider ; la fumée prod se relance dans le run publier, puis ✅ et badge Latest. Retour arrière : git revert ou promouvoir une ancienne version." width="760"></p>

| | Qui | Quoi | Comment savoir que c'est fait |
|---|---|---|---|
| 1 | Vous | Une PR qui change `app/`, puis sa fusion | Check `tests / app` vert sur la PR |
| 2 | **livrer**, tout seul | Teste, construit l'image, la met en dev, vérifie que dev répond | Run **livrer** vert dans **Actions** ; dev montre le changement |
| 3 | Vous, quand dev vous convient | Lien **Mettre en prod** du run **livrer**, puis **Publish release** | La version `v1.4.1` apparaît dans **Releases** |
| 4 | **publier**, tout seul | Vérifie que cette version est bien celle de dev, puis ouvre la PR « prod: … (v1.4.1) » | Une PR « prod: » vous attend |
| 5 | Vous | Relire et fusionner cette PR : **c'est la validation de la prod** | Commentaire « ✅ … en prod, vérifiée » sur la PR ; badge **Latest** dans **Releases** |

À retenir :

- **Dev est automatique, la prod ne l'est jamais.** Rien ne part en prod sans une version publiée, puis sa PR
  fusionnée, par vous.
- **Une version** (*release* sur GitHub) est un numéro posé sur un état du code qui a tourné en dev. Le numéro est
  proposé (`v1.4.0` → `v1.4.1`). Changez-le avant de publier pour une fonctionnalité (`v1.5.0`) ou une rupture
  (`v2.0.0`). Une version peut regrouper plusieurs fusions : tout ce qui part en dev n'a pas à partir en prod.
- **Un run rouge arrête la chaîne** : aucune version n'est proposée. Ouvrez le run, lisez l'étape en échec, puis
  cherchez son message dans le
  [dépannage](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#dépannage). Un check
  `REFUS …` se corrige avec la
  [table des règles](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#les-règles).
- **Revenir en arrière** : `git revert` de la PR « prod: », ou **Actions → promouvoir → Run workflow** avec une
  version déjà publiée (`v1.4.0`).
- **Changer la structure** (port, variable) : d'abord un patch dans `dev/`, puis dans `base/` une fois validé.
  `base/` part dans les deux clusters à la fois.
- **Où regarder** : **Actions** pour ce qui tourne, **Releases** pour les versions, **Deployments** (colonne de droite
  du dépôt) pour ce qui est en ligne en dev et en prod. En cas de doute, **Deployments** fait foi.

Les cas particuliers (relancer une livraison, livrer sans GitHub App, app sans `smoke: true`, app protégée par Access,
deux livraisons en même temps) sont dans
[Construire et livrer avec GitHub Actions](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#construire-et-livrer-avec-github-actions).

## Remplacer l'exemple par votre app

Remplacez le contenu de `app/` (le `Dockerfile` construit depuis `app/`), puis adaptez `deploy/<projet>/base/app.yaml` :
[déployer votre propre application](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#déployer-votre-propre-application).
Votre image doit :

- tourner **sans root** et écouter sur un **port supérieur à 1024** (8080 dans l'exemple ; les images
  « unprivileged » le font déjà) ;
- répondre sur `/health` avec sa version, comme l'exemple : c'est ce que la fumée vérifie ;
- être construite pour `linux/amd64` et publiée sur `ghcr.io`, `docker.io`, `quay.io`, `registry.k8s.io` ou
  `rg.fr-par.scw.cloud` : **livrer** s'en charge.

L'image s'écrit toujours avec son **digest** (`nom:tag@sha256:…`) dans `deploy/` : sans lui, le cluster la refuse.
**livrer** l'écrit à votre place ; à la main, seulement pour une image construite ailleurs.

## Pour aller plus loin

- **[Usage courant](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md)** : comment ça marche, la
  livraison automatique en détail (livrer, publier, promouvoir, fumee, Releases, Deployments), vos accès, `kubectl` en
  lecture sur dev, vos données, les secrets.
- **[Référence](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md)** : règles et messages de
  refus, quotas, réseau, dépannage, et ce que le homelab ne garantit pas (à lire avant d'y mettre quoi que ce soit
  d'important).
- **Code et déploiement dans un seul dépôt** : c'est une simplification pour démarrer. La cible, ce sont
  [deux dépôts](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#deux-dépôts-deux-rôles).

Le check `homelab` vient de [aslon/homelab-tenant-kit](https://github.com/aslon/homelab-tenant-kit), épinglé par SHA ;
Dependabot propose chaque nouvelle version. Il vous avertit aussi quand les workflows de votre dépôt sont en retard
sur ce modèle, avec la commande qui les met à jour. **Vert ne veut pas dire admis** : la CI ne voit ni la compatibilité de
votre image avec le bac à sable du homelab (gVisor) ni le déchiffrement de vos secrets ; Argo CD reste le juge.
