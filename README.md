# Dépôt de déploiement d'un projet du homelab

Ce dépôt décrit **ce qui tourne** pour votre projet sur le homelab. Vous le copiez, vous le personnalisez, et une page
d'exemple est en ligne.

Il contient aussi une **petite app d'exemple** (dossier `app/`) qui parcourt toute la chaîne : tests, construction de
l'image, livraison en dev, version, mise en production. Vous faites le chemin complet une fois avec elle, sans rien
écrire, puis vous la remplacez par la vôtre.

Trois jalons, dans l'ordre :

1. **La page d'exemple en dev** (étapes 1 à 3), sur `https://<projet>.alson-dev.fr`.
2. **L'app d'exemple livrée en dev toute seule**, à chaque fusion (étapes 4 et 5).
3. **La production** (étape 6), sur `https://<projet>.alson-lab.fr`.

Comptez une demi-heure pour le premier jalon, hors attente de l'admin.

Tout n'est pas obligatoire. Ce que vous risquez en sautant un geste :

| Geste | | Sans lui |
|---|---|---|
| Étapes 1 à 3 : dépôt, clés, `init.sh`, première PR | **Obligatoire** | Rien n'est déployé |
| Étape 1 : autoriser les workflows à ouvrir des PR | **Obligatoire** pour livrer votre code | Chaque livraison s'arrête à l'ouverture de sa PR |
| Étape 3 : protéger `main` (avec un compte GitHub gratuit : sur un dépôt public seulement) | **Recommandé** | Une poussée ou une fusion sans relecture ni vérification part en production |
| Étape 4 : visibilité de l'image | **Obligatoire** pour livrer votre code | Le cluster ne peut pas télécharger l'image |
| Étape 6 : production | Quand vous êtes prêts | Votre app reste en dev, visible des seules personnes admises sur le homelab |
| `kubectl` sur votre poste | Facultatif | Rien : le check de la PR fait la même vérification |

> **Fusionner sur `main`, c'est déployer.** Dev et prod sont deux dossiers, pas deux branches : le cluster dev lit
> `deploy/<projet>/dev/`, le cluster prod lit `deploy/<projet>/prod/`. Une branche sert seulement à préparer une PR.

**Lisez d'abord la [vue d'ensemble](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md)**
(5 minutes). Un mot inconnu ? Voir le
[glossaire](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md#glossaire).

## Avant de commencer

**Une fois, avant votre premier projet : envoyez votre compte GitHub à l'admin du homelab**, par message. Il vous
admet sur le homelab et vous répond. Ensuite, vous ouvrez vos projets vous-même.

**Le projet standard** s'ouvre par le [guichet](#le-guichet) : vous en êtes le seul membre, sa prod est ouverte à
tout Internet, et son app dispose d'office de ceci, en dev comme en prod :

| | D'office |
|---|---|
| Processeur | 2 cœurs réservés, 4 au maximum |
| Mémoire | 2 Gi réservés, 4 Gi au maximum |
| Conteneurs (pods) | 20 |
| Stockage | 5 volumes de 10 Gi au plus, 20 Gi en tout |
| Sorties vers Internet | ports 80 et 443 |
| Images | `docker.io`, `ghcr.io`, `quay.io`, `registry.k8s.io`, `rg.fr-par.scw.cloud` |

L'app d'exemple n'en utilise qu'une fraction.

**Il vous faut autre chose ?** D'autres membres, une prod réservée à vos membres, plus de ressources : `./init.sh`
vous pose les questions et écrit votre demande dans un fichier, que vous envoyez à l'admin. Il vous répond avant de
créer le projet, puis vous remet un fichier `cles-<projet>.pub` : vos deux **clés de déploiement**, une par cluster
(étape 1).

**Vos adresses**, dans les deux cas : `https://<projet>.alson-dev.fr` (dev), `https://<projet>.alson-lab.fr` (prod)
et `https://argocd-dev.alson-lab.fr`. L'admin ouvre dev et la prod en une fois : ensuite, vous êtes autonomes.

**Une autre app ?** Un projet, c'est un dépôt et une app : une autre app est un autre projet, dans un nouveau dépôt.
Relancez la même ligne, avec un autre nom.

Sur votre poste, macOS ou Linux : `git`, `bash` et `perl` (présents d'office), [`gh`](https://cli.github.com)
connecté (`gh auth login`) sur le compte donné à l'admin, et
[`kubeseal`](https://github.com/bitnami-labs/sealed-secrets#kubeseal) (pour le guichet, et pour une image privée à
l'étape 4). **`gh` ou `kubeseal` vous manque ?** La ligne ci-dessous propose de les installer, et de lancer
`gh auth login`.

## En une ligne (recommandé)

Depuis le dossier où vous rangez vos dépôts :

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh)
```

Le script vérifie votre poste, demande le nom du projet et la visibilité du dépôt, crée `<vous>/<projet>-deploy`
depuis ce modèle, le clone, puis lance `./init.sh`.

**Si `gh` ou `kubeseal` manque** (ou est là mais ne se lance pas), il propose de l'installer et attend votre
accord :

- une version fixée, téléchargée depuis la page des versions de son éditeur sur github.com ;
- la somme SHA-256 de l'archive est vérifiée avant de l'ouvrir ;
- le binaire est posé dans `~/.local/bin`, sans `sudo` ni gestionnaire de paquets ;
- vos fichiers de profil ne sont pas modifiés : le script affiche la ligne à y ajouter pour retrouver ces outils
  dans vos prochains terminaux, et `./init.sh` les retrouve seul.

Si `gh` n'est pas connecté, il propose de lancer `gh auth login`. C'est `gh` qui mène la connexion : il range votre
jeton dans le trousseau du système (sur un Linux sans trousseau : en clair, dans `~/.config/gh/hosts.yml`) et vous
propose de faire passer git par lui (`~/.gitconfig`). Le script, lui, n'écrit hors du nouveau dossier que dans
`~/.local/bin`.

**Le poste seul**, sans créer de projet (dans un dépôt du modèle : `./demarrer.sh --prerequis`) :

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh) --prerequis
```

**Sans téléchargement, en deux lignes**, pour le même résultat :

```bash
gh repo create <vous>/<projet>-deploy --template aslon/homelab-tenant-template --private --clone
cd <projet>-deploy && ./init.sh
```

Pour relire le script avant de le lancer : `curl -fsSLo demarrer.sh https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh`, puis `bash demarrer.sh`.

`./init.sh` pose trois questions au plus :

1. le nom du projet, proposé d'après le dépôt ;
2. si le projet est standard ;
3. pour un projet standard, si l'admin a confirmé votre compte. Sinon il s'arrête sans rien écrire et vous dit quoi
   lui envoyer.

Puis il fait les étapes 1 à 3 ci-dessous, sauf ce qui revient à l'admin, et s'arrête avant toute fusion :

- il personnalise le dépôt (étape 2) ;
- il protège `main` (ruleset de l'étape 3) ;
- il règle Actions (étape 1, point 3) ;
- il ouvre la première PR, après votre confirmation ;
- **projet standard** : il crée et pose les clés de déploiement, puis dépose votre demande au [guichet](#le-guichet) ;
- **autre projet** : il demande les membres, l'image, la prod et vos besoins, et écrit `demande-<projet>.yaml` à
  côté du dépôt, à envoyer à l'admin.

Relancé, `./init.sh` ne repose pas les questions : il dit où vous en êtes.

**Dépôt privé : GitHub Pro recommandé** (≈ 4 $/mois). Sans lui, GitHub refuse la protection de `main` : `init.sh` le
dit par un avertissement, à recopier à l'admin, et continue.

**Projet hors guichet, à la réponse de l'admin**, avec le fichier de clés reçu :

```bash
./init.sh <projet> --gh --cles ~/Downloads/cles-<projet>.pub
```

Il vérifie que le fichier est bien celui de votre dépôt, affiche les deux clés et l'adresse où les coller (**Settings
→ Deploy keys**, « Allow write access » décoché), attend votre Entrée, puis vérifie qu'elles sont en place, en
lecture seule. Ensuite : fusionnez la PR (étape 3, point 3) et suivez l'étape 3 à partir du point 4.

Les étapes 1 à 3 décrivent les mêmes gestes à la main.

## Le guichet

Le guichet ouvre un projet standard sans échange de clés : `./init.sh` dépose votre demande, l'admin la valide.

| | Limite |
|---|---|
| Apps par personne, tous projets confondus | 3, sauf accord de l'admin |
| Demandes | une par personne et par jour |
| Nom du projet | minuscules et chiffres, une lettre en tête, 2 à 31 caractères |
| Dépôt | `<projet>-deploy`, sur le compte qui dépose la demande : le guichet ne lit que cette adresse |

Après votre confirmation, `./init.sh` :

- crée les deux clés de déploiement et pose leurs clés publiques sur votre dépôt, en lecture seule ;
- scelle chaque clé privée pour son cluster : elle ne quitte pas votre poste et n'y reste pas ;
- dépose la demande sur le [guichet](https://github.com/aslon/guichet).

**Le guichet est un dépôt public.** Votre demande y montre le nom du projet, celui de l'app, votre compte GitHub et
les deux valeurs scellées. N'y collez jamais une clé privée.

Ensuite :

1. **Ne modifiez pas la demande et ne la commentez pas** : elle serait refusée, et il faudrait en déposer une
   nouvelle.
2. **Fusionnez la PR de votre dépôt** quand le check **homelab / verifier** dit OK.
3. **Attendez l'admin** : il relit la demande et la valide. Ce n'est pas immédiat.
4. **Relancez `./init.sh`** quand vous voulez : il dit où en est la demande, sans rien changer. Dès que
   `https://<projet>.alson-dev.fr` répond, il propose de fermer la demande : répondez `o`.

Résultat : la page « Bonjour depuis le homelab » s'affiche sur `https://<projet>.alson-dev.fr` (première connexion :
étape 3, point 5). La suite commence à l'étape 4.

**Demande refusée ?** L'admin la ferme, avec le motif. Supprimez les clés `argocd-dev` et `argocd-prod` de votre dépôt
(**Settings → Deploy keys**), corrigez, puis relancez `./init.sh` : il dépose une nouvelle demande.

Sans les questions : `./init.sh <projet> --gh --demande` fait la même chose.

## 1. Créer votre dépôt

1. **Créer le dépôt.** En haut de cette page : **Use this template → Create a new repository**. Nom :
   `<projet>-deploy`. Visibilité : **Private** si votre code ne doit pas être lu (GitHub Pro recommandé, ci-dessous),
   sinon **Public**.

   Un dépôt **public** applique la protection de `main` (étape 3), même avec un compte GitHub gratuit. Un dépôt
   **privé** ne l'applique qu'avec un plan payant (Pro, Team ou Enterprise) : en gratuit, GitHub refuse même de
   l'enregistrer (« Upgrade to GitHub Pro »), et une fusion sans PR ni vérification partirait en production.
2. **Donner au homelab le droit de lire le dépôt** (projet hors guichet ; par le guichet, `./init.sh` l'a fait).
   Dans le nouveau dépôt : **Settings → Deploy keys → Add deploy
   key**. Collez la première ligne du fichier `cles-<projet>.pub` reçu, laissez « Allow write access » **décoché**,
   validez. Recommencez avec la seconde.
3. **Autoriser les workflows à ouvrir des PR.** **Settings → Actions → General → Workflow permissions** : cochez
   **Allow GitHub Actions to create and approve pull requests**, puis **Save**. Les workflows de livraison ouvrent
   leurs PR « dev: » et « prod: », et approuvent la vérification de ces seules PR : sans ce réglage, chaque livraison
   s'arrête à l'ouverture de sa PR.

Résultat : deux clés en lecture seule dans **Deploy keys**, et le réglage coché. Le homelab lit votre dépôt, il n'y
écrit jamais.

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
   il faut un plan payant (Pro, Team ou Enterprise) : sinon GitHub refuse d'enregistrer la règle.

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
4. **Attendez l'admin** : il valide votre demande du guichet (`./init.sh` relancé dit où elle en est), ou, hors
   guichet, il vous écrit que c'est ouvert. Avant, ni la page ni Argo CD ne s'ouvrent : c'est normal.
5. **Ouvrez `https://<projet>.alson-dev.fr`.** La première fois :
   - l'écran Cloudflare Access propose deux boutons : choisissez **Authentik** (« Google » est réservé aux admins) ;
   - connectez-vous avec le compte **GitHub** que vous avez donné à l'admin ;
   - Authentik vous fait enregistrer un second facteur : une application de codes, ou Touch ID, Windows Hello, une
     clé de sécurité.

   Détail et conseils : [vos accès](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#vos-accès).

Résultat : la page « Bonjour depuis le homelab » s'affiche. Sur `https://argocd-dev.alson-lab.fr` (bouton « Log in via
Authentik », même connexion une seconde fois), votre app `<projet>-<projet>` est **Synced** (à jour avec `main`) et
**Healthy** (elle tourne).

**Pas de page dix minutes après la réponse de l'admin ?** Cherchez votre message d'erreur dans le
[dépannage](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#dépannage) : « That account does
not have access », « 404 page not found », `ComparisonError`.

**Deux croix rouges dans l'onglet Actions : c'est normal à ce stade.** Votre page est en ligne. Ces deux workflows
servent à livrer votre code, et ne sont pas encore réglés :

| Workflow en rouge | Pourquoi | Que faire |
|---|---|---|
| **fumee** | Il interroge une adresse `/health` que la page d'exemple n'a pas | Rien : il passe au vert à l'étape 5 |
| **livrer** | Il a construit l'image de `app/`, mais elle est encore privée (« Image privée sans jeton ») : il s'arrête avant de la mettre en dev, la page d'exemple reste en place | Rien : l'étape 4 règle l'image, puis relancez-le (**Re-run all jobs**) |

GitHub peut vous envoyer un courriel pour chacun de ces échecs : ignorez-les.

**Jalon : la page d'exemple est en dev.**

## 4. Préparer la livraison automatique (une fois)

Le dossier `app/` contient une petite app Python : une page, une adresse `/health`, ses tests, son `Dockerfile`. À
partir d'ici, le workflow **livrer** la construit et la met en dev à chaque fusion. Un réglage, une seule fois.

En dev, `/health` répond sans connexion : **livrer** peut vérifier que dev répond.

### La visibilité de l'image

**Obligatoire.** Le run **livrer** de l'étape 3 a déjà construit une première image. Elle est **privée** à sa
création : le cluster ne peut pas la télécharger. Une image contient votre code (en clair pour Python ou Node). Choisissez :

- **code public** (dépôt public) : votre profil ou organisation → **Packages** → `<projet>` → **Package settings →
  Change visibility → Public** ;
- **code non public** (le cas d'un dépôt privé) : gardez-la privée et donnez au cluster un jeton de lecture scellé.
  Une fois : créez un compte machine en lecture sur le paquet, installez `kubeseal` (`./demarrer.sh --prerequis` le
  propose), puis lancez
  `./init.sh --registre <compte-machine>`, qui demande le jeton de ce compte
  ([pas à pas](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#image-publique-ou-privée)).

Le paquet `<projet>` n'apparaît pas encore dans **Packages** ? Faites ce réglage après le premier run **livrer** de
l'étape 5, puis relancez ce run (**Re-run all jobs**).

Les PR de livraison sont ouvertes et vérifiées par les workflows eux-mêmes (réglage de l'étape 1) : aucune GitHub
App à créer. Elle reste possible en repli, si GitHub change ce fonctionnement : le run **livrer** le dit
(« Approbation refusée par GitHub ») et renvoie à
[livrer avec une GitHub App](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#livrer-avec-une-github-app).

## 5. Première livraison de votre code

1. Changez `app/` (par exemple le message de `app/main.py`), ouvrez une PR, fusionnez-la.
2. Onglet **Actions** : le run **livrer** enchaîne les tests, la construction de l'image, une PR « dev: … » fusionnée
   toute seule, la vérification de dev, puis la proposition d'une version. Comptez 5 à 10 minutes.
3. Run vert : `https://<projet>.alson-dev.fr` affiche votre changement.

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

Les cas particuliers (relancer une livraison, livrer avec une GitHub App, app sans `smoke: true`, app protégée par Access,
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
