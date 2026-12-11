# TP noté – Renforcement Développement Web (M1 DEV)

Conteneurisation, orchestration Kubernetes et CI/CD de l'application **gestion-produits** (PHP 8 / MySQL 8.4).

- Dépôt du code : https://github.com/RoshenR/gestion-produits-tp
- Pipeline : https://github.com/RoshenR/gestion-produits-tp/actions

## Structure

```
gestion-produits/
├── php/
│   ├── Dockerfile              # image PHP 8.3 + Apache + pdo_mysql
│   └── www/                    # code de l'application (connect.php lit les variables d'environnement,
│                               #  version.php ajouté : version + nom du conteneur/pod)
├── database/
│   ├── Dockerfile              # image MySQL 8.4 initialisée avec le dump
│   └── gestion_produits.sql
├── docker-compose.yml          # les 2 conteneurs en une commande
├── .env.example                # ports externes, version, registre, identifiants
├── k8s/
│   ├── kind-config.yaml        # cluster Kind local (NodePort 30080 publié sur localhost)
│   ├── Secret.yaml             # identifiants MySQL
│   ├── Deployment.yaml         # PVC + Deployment MySQL + Deployment PHP (3 réplicas)
│   └── Service.yaml            # Service db (ClusterIP) + Service gestion-produits (NodePort)
├── .github/workflows/ci-cd.yml # pipeline GitHub Actions
├── scripts/demo-k8s.ps1        # démonstration scaling / load balancing / résilience / persistance
└── docs/preuves-kubernetes.txt # sortie complète de la démonstration
```

---

## Partie 1 – Conteneurisation avec Docker

### Choix techniques
- **Un conteneur PHP** (`php:8.3-apache` + extension `pdo_mysql`) et **un conteneur MySQL** (`mysql:8.4`).
- `connect.php` lit `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASSWORD` (valeurs d'origine par défaut) : l'application utilise un utilisateur MySQL dédié et non `root`.
- Le dump SQL d'origine commence par la ligne parasite `Enter password:` (sortie de `mysqldump`) qui fait échouer l'import : elle est retirée au build de l'image MySQL, puis le dump est placé dans `/docker-entrypoint-initdb.d/` (exécuté au premier démarrage uniquement).
- **Données persistantes** : volume `db-data` pour `/var/lib/mysql` et volume `uploads` pour les photos des produits (initialisé avec les photos d'origine de l'image).
- Droits du dossier `uploads` corrigés dans l'image (`775`, propriétaire `www-data`), équivalent du `chmod` demandé par le README.
- Healthcheck MySQL : le conteneur PHP ne démarre qu'une fois la base prête (`depends_on: condition: service_healthy`).

### Commandes pour construire les images
```bash
# Avec Docker Compose (utilise APP_VERSION et REGISTRY du fichier .env)
cp .env.example .env
docker compose build

# Ou directement avec docker build
docker build -t ghcr.io/roshenr/gestion-produits-php:1.0.0 --build-arg APP_VERSION=1.0.0 ./php
docker build -t ghcr.io/roshenr/gestion-produits-db:1.0.0  --build-arg APP_VERSION=1.0.0 ./database

# Publication (faite automatiquement par le pipeline CI/CD)
docker push ghcr.io/roshenr/gestion-produits-php:1.0.0
docker push ghcr.io/roshenr/gestion-produits-db:1.0.0
```

### Lancement
```bash
docker compose up -d
# Application : http://localhost:8080  (login admin / password)
# Version     : http://localhost:8080/version.php
```

Paramétrage par le fichier `.env` (ou des variables d'environnement) :

| Variable | Rôle | Défaut |
|---|---|---|
| `APP_VERSION` | version de l'application = tag des images | `1.0.0` |
| `HTTP_PORT` | port externe de l'application | `8080` |
| `DB_PORT` | port externe de MySQL | `3307` |
| `REGISTRY` | registre des images | `ghcr.io/roshenr` |
| `DB_ROOT_PASSWORD`, `DB_USER`, `DB_PASSWORD` | identifiants MySQL | `root`, `gestion`, `gestion` |

Exemple : `HTTP_PORT=9090 APP_VERSION=1.0.2 docker compose up -d`

### Images publiées (GitHub Container Registry)
- https://github.com/users/RoshenR/packages/container/package/gestion-produits-php → `docker pull ghcr.io/roshenr/gestion-produits-php:latest`
- https://github.com/users/RoshenR/packages/container/package/gestion-produits-db → `docker pull ghcr.io/roshenr/gestion-produits-db:latest`

Tags : `1.0.<numéro du run CI>`, `sha-<commit>`, `latest`.

### Tests réalisés
- Connexion `admin` / `password`, liste des produits, ajout d'un produit avec photo.
- `docker compose down` puis `docker compose up -d` : le produit ajouté et sa photo sont toujours présents.

---

## Partie 2 – Orchestration avec Kubernetes

### Cluster
```bash
kind create cluster --config k8s/kind-config.yaml   # cluster "gestion-produits"
kubectl config use-context kind-gestion-produits
kubectl get nodes
```

### Déploiement
```bash
kubectl apply -f k8s/Secret.yaml -f k8s/Deployment.yaml -f k8s/Service.yaml
kubectl rollout status deployment/gestion-produits
# Application : http://localhost:30080
```

- **Stockage persistant** : 3 PersistentVolumeClaims – `mysql-data` (base), `uploads` (photos partagées par tous les pods PHP), `sessions` (sessions PHP partagées).
- **Sessions partagées** : sans elles, un utilisateur connecté sur un pod serait renvoyé à la page de connexion quand le Service l'envoie sur un autre pod. Le dossier de sessions PHP est donc sur un volume commun.
- Un `initContainer` copie les photos d'origine dans le volume `uploads` (sans écraser l'existant) et donne les droits à Apache.
- MySQL : 1 réplica, stratégie `Recreate` (jamais deux instances sur le même volume). PHP : 3 réplicas, `RollingUpdate` sans indisponibilité, sondes `readiness`/`liveness` sur `/version.php`.
- Service `db` en ClusterIP (interne), Service `gestion-produits` en **NodePort 30080**.
- Remarque : sur un cluster à un seul nœud, un volume `ReadWriteOnce` peut être monté par plusieurs pods. Sur un cluster multi-nœuds, il faudrait une classe de stockage `ReadWriteMany` (NFS, EFS, Azure Files…).

### Scaling et load balancing
```bash
kubectl scale deployment/gestion-produits --replicas=3
kubectl get pods -l app=gestion-produits
# chaque réponse indique le pod qui l'a servie :
for i in $(seq 1 30); do curl -s localhost:30080/version.php; echo; done
```

Démonstration complète : `pwsh scripts/demo-k8s.ps1` → sortie dans `docs/preuves-kubernetes.txt`, par exemple :
```
===== Load balancing sur 3 réplicas (30 requêtes) =====
   7 requêtes -> gestion-produits-cbd894d46-8blgg
  11 requêtes -> gestion-produits-cbd894d46-kz2p9
  12 requêtes -> gestion-produits-cbd894d46-t7zmw
```
Le script montre aussi : le passage de 1 à 3 puis 5 réplicas, la session conservée d'un pod à l'autre, le remplacement automatique d'un pod supprimé, et un produit ajouté qui reste présent après le redémarrage de MySQL.

---

## Partie 3 – CI/CD (GitHub Actions)

Fichier : `.github/workflows/ci-cd.yml`, déclenché à chaque push sur `main` (ou manuellement).

1. **build** (runner GitHub `ubuntu-latest`) : construit les images PHP et MySQL en parallèle (matrice), les publie sur GHCR avec les tags `1.0.<run>`, `sha-<commit>` et `latest`. Authentification par le `GITHUB_TOKEN` du pipeline, sans secret à gérer.
2. **deploy** (runner **auto-hébergé** `self-hosted, kind`, installé sur la machine du cluster, car un runner cloud ne peut pas joindre un cluster local) :
   - récupère les images publiées sur GHCR ;
   - les charge dans le cluster Kind ;
   - applique les manifestes `k8s/` ;
   - met à jour l'image des Deployments (`kubectl set image`) et attend la fin du rolling update ;
   - **test de fumée** : vérifie que `http://localhost:30080/version.php` renvoie bien la nouvelle version, sinon le pipeline échoue.

Chaque push produit une nouvelle version (`1.0.<run>`) visible dans `version.php` et dans `kubectl rollout history deployment/gestion-produits`.

### Démonstration du pipeline
1. Modifier un fichier (par exemple un titre dans `php/www/home.php`), puis `git commit` et `git push`.
2. Suivre le run dans l'onglet **Actions** : `build` (×2) puis `deploy`.
3. Constater la nouvelle version : `curl localhost:30080/version.php` et `kubectl rollout history deployment/gestion-produits`.

Lancement du runner auto-hébergé (s'il n'est pas démarré) :
```powershell
cd C:\Users\ricar\actions-runner
.\run.cmd
```
