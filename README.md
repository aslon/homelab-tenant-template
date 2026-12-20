# Mettre votre app en ligne sur le homelab

Une commande, et votre app a deux adresses :

- **`https://<projet>.alson-dev.fr`**, pour l'essayer (dev), visible des seules personnes admises sur le homelab ;
- **`https://<projet>.alson-lab.fr`**, pour vos utilisateurs (prod), ouverte à tout Internet.

Pas de serveur à gérer : tout se passe dans GitHub. Une PR fusionnée part en dev toute seule ; la prod part quand
vous publiez une version.

Votre app tourne en **conteneur** sur **Kubernetes** : deux clusters, un pour dev, un pour prod. Ce dépôt en contient
la description (dossier `deploy/`, fichiers Kubernetes assemblés par Kustomize), que chaque cluster applique tout seul
(Argo CD). Pas besoin de connaître Kubernetes pour démarrer ; quelques bases suffiront pour adapter votre app
([Kustomize en 2 minutes](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#kustomize-en-2-minutes)).

Pour commencer, une app d'exemple déjà prête fait tout le parcours. Vous la remplacez ensuite par la vôtre.

## Démarrer

**Prérequis** : un compte GitHub, et un Mac ou un Linux avec un terminal. Les outils qui manquent s'installent à la
demande.

1. **Une fois** : envoyez votre compte GitHub à l'admin du homelab, et attendez sa réponse.
2. **Une ligne**, depuis le dossier où vous rangez vos dépôts :

   ```bash
   bash <(curl -fsSL https://raw.githubusercontent.com/aslon/homelab-tenant-template/main/demarrer.sh)
   ```

   Donnez le nom du projet et acceptez ce qu'elle propose : elle crée votre dépôt `<vous>/<projet>-deploy` et demande
   l'ouverture du projet.
3. **Quelques minutes plus tard**, votre projet est ouvert.
4. **Fusionnez la PR** de votre dépôt quand le check **homelab / verifier** est vert.
5. **Ouvrez `https://<projet>.alson-dev.fr`** : la page « Bonjour depuis le homelab » s'affiche. La première fois,
   choisissez **Authentik**, connectez-vous avec votre compte GitHub, puis enregistrez un second facteur (Touch ID,
   une clé de sécurité ou une application de codes).

**Un doute, à tout moment** : relancez `./init.sh` dans votre dépôt, il dit où vous en êtes et quoi faire.

Une croix rouge sur **livrer**, dans l'onglet **Actions**, est normale à ce stade : l'étape suivante la règle.

Le détail (ce que fait la commande, un projet à plusieurs ou avec plus de ressources, les mêmes gestes à la main) :
[démarrer en détail](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#démarrer-en-détail).

## Livrer votre code

**Fusionner sur `main`, c'est déployer** : le dossier `deploy/<projet>/dev/` part en dev, `deploy/<projet>/prod/` en
prod ; une branche ne sert qu'à préparer une PR. Le workflow **livrer** construit l'app de `app/` et la met en dev à
chaque fusion. Un réglage, une seule fois : la
**visibilité de l'image**, privée à sa création, que le cluster ne peut pas télécharger.

- **Code public** (dépôt public) : votre profil → **Packages** → `<projet>` → **Package settings → Change visibility →
  Public**.
- **Code non public** : gardez l'image privée, et donnez au cluster un jeton de lecture
  ([pas à pas](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#image-publique-ou-privée)).

Puis relancez le run **livrer** en échec (**Re-run all jobs**). Ensuite, à chaque changement :

1. Changez `app/` (par exemple le message de `app/main.py`), ouvrez une PR, fusionnez-la.
2. Le run **livrer** teste, construit, met en dev et vérifie : 5 à 10 minutes.
3. Run vert : `https://<projet>.alson-dev.fr` affiche votre changement.

Run rouge : ouvrez-le, lisez l'étape en échec, et cherchez son message dans le
[dépannage](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md#dépannage).

## Mettre en production

`https://<projet>.alson-lab.fr` est ouverte dès le départ, **à tout Internet**. Chaque fois que dev vous convient :

1. Dans le dernier run **livrer** vert, suivez le lien **Mettre en prod**, puis **Publish release**.
2. Le workflow **publier** ouvre une PR « prod: … ». Relisez-la et fusionnez-la : **c'est votre validation**.
3. Quelques minutes plus tard, un commentaire confirme : « ✅ v1.0.0 est en prod, vérifiée ».

**Dev est automatique, la prod ne l'est jamais.** Revenir en arrière : `git revert` de la PR « prod: », ou
**Actions → promouvoir** avec une version déjà publiée.

<p align="center"><img src="https://raw.githubusercontent.com/aslon/homelab-tenant-kit/main/docs/images/version.svg" alt="Vous : PR de code, tests, fusion. Automatique (livrer) : tests, build, PR dev fusionnée sur checks verts, fumée de dev, brouillon de version. Vous : publier la version, lien « Mettre en prod » (numéro modifiable). Automatique (publier) : vérification, PR prod avec la même image. Vous : la fusionner = valider ; la fumée prod se relance dans le run publier, puis ✅ et badge Latest. Retour arrière : git revert ou promouvoir une ancienne version." width="760"></p>

## Remplacer l'exemple par votre app

Remplacez le contenu de `app/`, puis adaptez `deploy/<projet>/base/app.yaml`
([pas à pas](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md#déployer-votre-propre-application)).
Votre image doit tourner **sans root**, écouter sur un **port supérieur à 1024** et répondre sur `/health` avec sa
version, comme l'exemple.

## Avec un assistant de code

Vous codez avec une IA (Claude Code, Codex, Cursor…) ? Elle connaît déjà les règles du homelab : elle les lit toute
seule dans le fichier `AGENTS.md` de ce dépôt. Demandez-lui simplement ce que vous voulez (« ajoute une base SQLite »,
« passe ce secret à l'app ») : elle écrit ce que les clusters acceptent.

Ne modifiez pas `AGENTS.md`, il se met à jour avec le homelab. Vos propres consignes vont dans `CLAUDE.md`.

## Pour aller plus loin

- **[Vue d'ensemble](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md)** (5 minutes) et
  son [glossaire](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/vue-ensemble.md#glossaire).
- **[Usage courant](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/usage.md)** : le démarrage en
  détail, la livraison automatique, vos accès, `kubectl` sur dev, vos données, les secrets.
- **[Référence](https://github.com/aslon/homelab-tenant-kit/blob/main/docs/reference.md)** : règles et messages de
  refus, quotas, dépannage, et ce que le homelab ne garantit pas (à lire avant d'y mettre quoi que ce soit
  d'important).
