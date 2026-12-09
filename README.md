# NovaCart – Conteneurisation avec Docker

Conteneurisation de la plateforme e-commerce NovaCart avec Docker Compose.

> Projet en cours : application, base de données et cache conteneurisés.
> À venir : reverse proxy, environnement de production, supervision, tests.

## Services

| Service | Rôle | Image |
|---------|------|-------|
| app | API Flask | `python:3.12.7-slim` (Dockerfile maison, multi-étapes) |
| db | Base de données | `postgres:15.8-alpine` |
| cache | Cache applicatif | `redis:7.4.1-alpine` |

Routes de l'application :
- `/` : page d'accueil
- `/health` : état de santé
- `/visits` : écrit une visite dans PostgreSQL et incrémente un compteur Redis, puis renvoie les deux compteurs

## Prérequis

- Docker Engine ≥ 24
- Docker Compose ≥ 2 (commande `docker compose`)
- Git

## Installation et utilisation

### 1. Configurer l'environnement
```bash
cp .env.example .env
# Éditez .env avec vos valeurs (au minimum POSTGRES_PASSWORD)
```

### 2. Lancer l'environnement de développement
```bash
docker compose up -d --build
docker compose ps
```
Application : http://localhost:5000

### 3. Arrêter
```bash
docker compose down      # conserve les volumes
docker compose down -v   # supprime aussi les données
```
