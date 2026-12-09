# NovaCart – Conteneurisation avec Docker

Conteneurisation de la plateforme e-commerce NovaCart : une application web à plusieurs
services, déployée en une seule commande avec Docker Compose, avec deux environnements
(développement et production), des données persistantes et une supervision minimale.

## Architecture

```
                 Internet
                    │  port 80 (seul port public)
             ┌──────▼──────┐
             │    proxy    │  Nginx (reverse proxy)
             └──────┬──────┘
   réseau "public"  │
             ┌──────▼──────┐
             │     app     │  Python / Flask (gunicorn)
             └───┬─────┬───┘
   réseau        │     │
   "private"┌────▼──┐ ┌▼──────┐
            │  db   │ │ cache │
            │ PG 15 │ │ Redis │
            └───┬───┘ └───────┘
                │
        volume nommé db-data
```

| Service | Rôle | Image |
|---------|------|-------|
| proxy | Point d'entrée unique, reverse proxy | `nginx:1.27.2-alpine` (Dockerfile maison) |
| app | API Flask | `python:3.12.7-slim` (Dockerfile maison, multi-étapes) |
| db | Base de données | `postgres:15.8-alpine` |
| cache | Cache applicatif | `redis:7.4.1-alpine` |

Routes de l'application :
- `/` : page d'accueil
- `/health` : état de santé
- `/visits` : écrit une visite dans PostgreSQL et incrémente un compteur Redis, puis renvoie les deux compteurs

## Arborescence

```
.
├── app/
│   ├── Dockerfile            # build multi-étapes, utilisateur non root, HEALTHCHECK
│   ├── .dockerignore
│   ├── requirements.txt
│   └── src/app.py
├── proxy/
│   ├── Dockerfile
│   ├── .dockerignore
│   └── nginx.conf
├── docs/
│   ├── supervision.md        # choix de supervision / journalisation
│   └── test-output.txt       # résultat d'exécution de test.sh
├── docker-compose.yml        # base commune
├── docker-compose.override.yml  # développement
├── docker-compose.prod.yml   # production
├── test.sh
├── .env.example
├── .gitignore
└── README.md
```

## Prérequis

- Docker Engine ≥ 24
- Docker Compose ≥ 2 (commande `docker compose`)
- Git
- `bash` et `curl` pour `test.sh` (sous Windows : Git Bash)

## Installation et utilisation

### 1. Cloner le projet
```bash
git clone https://github.com/mathis-semery/NovaCart.git
cd NovaCart
```

### 2. Configurer l'environnement
```bash
cp .env.example .env
# Éditez .env avec vos valeurs (au minimum POSTGRES_PASSWORD)
```

### 3. Lancer l'environnement de développement
```bash
docker compose up -d --build
docker compose ps
```
Application : http://localhost (via le proxy). En dev, ports de débogage aussi ouverts :
app `5000`, db `5432`, cache `6379`.

### 4. Lancer l'environnement de production
```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```
Seul le port 80 du proxy est exposé.

### 5. Tester
```bash
./test.sh
```

### 6. Arrêter et nettoyer
```bash
docker compose down      # conserve les volumes
docker compose down -v   # supprime aussi les données
```
(En production, ajouter `-f docker-compose.yml -f docker-compose.prod.yml`.)

## Choix techniques

### Images Docker
- **Images officielles avec version précise** (aucun tag `latest`).
- **Build multi-étapes pour `app`** : l'étape `builder` installe les dépendances dans un
  virtualenv ; l'image finale ne récupère que ce virtualenv et le code → image plus légère.
- **Utilisateur non root** (`appuser`, uid 1000) pour exécuter l'application.
- **Ordre des instructions optimisé pour le cache** : `requirements.txt` est copié et installé
  avant le code, donc une modification du code ne relance pas `pip install`.
- **HEALTHCHECK** dans le Dockerfile de `app` (et de `proxy`).
- Variantes `slim` / `alpine` pour des images légères, `.dockerignore` pour réduire le contexte.
- **Dockerfiles minimaux** : seules les options utiles sont gardées ; les valeurs par défaut
  de Docker (`retries=3` des healthchecks, uid 1000 attribué par `useradd`) ne sont pas répétées.
- **Serveur gunicorn** avec un seul worker (valeur par défaut) : suffisant pour une application
  minimale limitée à 0,5 CPU en production. Pour plus de charge : `--workers (2 × CPU) + 1`.
- **Nginx** en configuration minimale (`proxy_pass` vers `app:5000`). Les en-têtes
  `X-Forwarded-*` ne sont pas transmis, car l'application ne les exploite pas.

### Docker Compose
- `docker-compose.yml` : les 4 services, 2 réseaux, le volume nommé `db-data`.
- **Réseaux** : `public` (proxy, app) et `private` (app, db, cache). Le proxy ne voit pas la base.
- **`depends_on` + `condition: service_healthy`** : db et cache sains → app → proxy.
- **Développement** (`docker-compose.override.yml`, chargé automatiquement) : code monté en
  volume avec rechargement à chaud (`gunicorn --reload`), ports exposés pour le débogage.
- **Production** (`docker-compose.prod.yml`) : images figées (aucun volume de code),
  aucun port interne exposé, `restart: always`, limites CPU/mémoire, réseau `private` en
  `internal: true` (pas d'accès Internet pour db/cache ; app garde l'accès via le réseau
  `public`, nécessaire pour que le proxy l'atteigne).

### Configuration et secrets
- Aucun mot de passe dans le dépôt ni dans les images : tout est dans `.env` (ignoré par Git),
  `.env.example` ne contient que des valeurs d'exemple.
- En **production**, le mot de passe de la base passe par un **secret Docker Compose**
  (`db_password`), monté dans `/run/secrets/db_password` ; PostgreSQL le lit via
  `POSTGRES_PASSWORD_FILE` et l'application via `DB_PASSWORD_FILE`. Le mot de passe
  n'apparaît donc pas dans les variables d'environnement des conteneurs
  (`docker inspect` ne le montre pas).
- En développement, le mot de passe est passé par variable d'environnement pour simplifier.

### Persistance
Les données PostgreSQL sont dans le volume nommé `db-data` : elles survivent à
`docker compose down` et à la recréation des conteneurs (seul `down -v` les supprime).
`test.sh` le prouve automatiquement.

Démonstration manuelle :
```bash
curl http://localhost/visits     # ex : {"db_visits": 3, ...}
docker compose down              # destruction des conteneurs
docker compose up -d --wait      # recréation
curl http://localhost/visits     # {"db_visits": 4, ...} → données conservées
```

### Supervision
Healthcheck sur chacun des 4 services et journalisation centralisée avec
`docker compose logs`. Détails et justification : [docs/supervision.md](docs/supervision.md).

### Tests (`test.sh`)
1. démarre la pile (`docker compose up -d --build --wait`) ;
2. vérifie que `/health` répond ;
3. vérifie l'écriture en base (le compteur de `/visits` augmente) ;
4. détruit puis recrée les conteneurs et vérifie que les données sont conservées ;
5. arrête la pile.

Résultat d'une exécution : [docs/test-output.txt](docs/test-output.txt).

## Difficultés rencontrées et solutions

- **Ordre de démarrage** : l'application plantait si PostgreSQL n'était pas encore prêt.
  Solution : healthchecks + `depends_on: condition: service_healthy`.
- **Mot de passe en dev vs prod** : PostgreSQL refuse que `POSTGRES_PASSWORD` et
  `POSTGRES_PASSWORD_FILE` soient définis ensemble. Solution : le fichier de base ne définit
  aucun mot de passe ; l'override de dev ajoute la variable, le fichier prod ajoute le secret.
- **Ports en dev avec réseau interne** : un réseau `internal: true` empêche la publication de
  ports. Solution : le réseau `private` n'est rendu interne que dans le fichier de production.
- **Fins de ligne sous Windows** : `test.sh` en CRLF ne s'exécute pas dans un conteneur/bash.
  Solution : `.gitattributes` force les fins de ligne LF.
- **Healthcheck du proxy qui échoue au 2e test** : sans `-O /dev/null`, le `wget` d'Alpine
  enregistre la page dans un fichier, puis refuse de l'écraser au test suivant
  (`can't open 'health': File exists`). Solution : `wget -q -O /dev/null`.
- **Variables de la base indispensables** : en simplifiant `docker-compose.yml`, la suppression
  de `POSTGRES_DB` / `POSTGRES_USER` du service `db` laissait `/health` fonctionner mais faisait
  échouer `/visits` (erreur 500, `password authentication failed for user "novacart"`) :
  PostgreSQL créait alors l'utilisateur `postgres` au lieu de `novacart`. `test.sh` a détecté
  le problème ; les deux variables ont été remises (il faut ensuite `docker compose down -v`,
  car la base n'est initialisée qu'au premier démarrage du volume).

## Sources

- Documentation Docker : https://docs.docker.com
- Documentation Docker Compose (secrets, healthchecks, fichiers multiples) : https://docs.docker.com/compose/
- Bonnes pratiques Dockerfile : https://docs.docker.com/develop/develop-images/dockerfile_best-practices/
- Documentation Nginx (`proxy_pass`) : https://nginx.org/en/docs/
- Images officielles Docker Hub : `postgres`, `redis`, `nginx`, `python` (variables `POSTGRES_*`, `*_FILE`)
- Documentation Flask : https://flask.palletsprojects.com/

Aucun code externe n'a été repris tel quel.
