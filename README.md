# NovaCart – Conteneurisation avec Docker

Conteneurisation de la plateforme e-commerce NovaCart : une application web à plusieurs
services, déployée en une seule commande avec Docker Compose, avec deux environnements
(développement et production), des données persistantes et une supervision minimale.

> Projet en cours. À venir : environnement de production (secrets, limites de ressources), script de tests.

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
│   └── supervision.md        # choix de supervision / journalisation
├── docker-compose.yml        # base commune
├── docker-compose.override.yml  # développement
├── .env.example
├── .gitignore
└── README.md
```

## Prérequis

- Docker Engine ≥ 24
- Docker Compose ≥ 2 (commande `docker compose`)

## Installation et utilisation

### 1. Cloner le projet
```bash
git clone <url-du-depot>
cd projet-novacart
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

### 4. Arrêter et nettoyer
```bash
docker compose down      # conserve les volumes
docker compose down -v   # supprime aussi les données
```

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

### Docker Compose
- `docker-compose.yml` : les 4 services, 2 réseaux, le volume nommé `db-data`.
- **Réseaux** : `public` (proxy, app) et `private` (app, db, cache). Le proxy ne voit pas la base.
- **`depends_on` + `condition: service_healthy`** : db et cache sains → app → proxy.
- **Développement** (`docker-compose.override.yml`, chargé automatiquement) : code monté en
  volume avec rechargement à chaud (`gunicorn --reload`), ports exposés pour le débogage.

### Persistance
Les données PostgreSQL sont dans le volume nommé `db-data` : elles survivent à
`docker compose down` et à la recréation des conteneurs (seul `down -v` les supprime).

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
