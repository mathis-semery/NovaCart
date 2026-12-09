# Supervision

## Vérification de santé de chaque service

| Service | Healthcheck | Défini dans |
|---------|-------------|-------------|
| proxy | `wget http://127.0.0.1/health` (traverse le proxy jusqu'à l'app) | `proxy/Dockerfile` |
| app   | requête Python sur `http://localhost:5000/health` | `app/Dockerfile` (instruction `HEALTHCHECK`) |
| db    | `pg_isready` | `docker-compose.yml` |
| cache | `redis-cli ping` | `docker-compose.yml` |

L'état est visible avec :

```bash
docker compose ps            # colonne STATUS : (healthy) / (unhealthy)
docker inspect --format '{{json .State.Health}}' <conteneur>
```

Les `depends_on` avec `condition: service_healthy` garantissent l'ordre de démarrage :
`db` + `cache` sains → `app` démarre → `app` saine → `proxy` démarre.

## Journalisation : choix de `docker compose logs`

Nous avons choisi la **consultation centralisée des logs avec `docker compose logs`**
plutôt que Prometheus + Grafana.

Justification :
- Aucun service supplémentaire à faire tourner (pas de surcoût mémoire/CPU).
- Tous les services écrivent sur la sortie standard (gunicorn, nginx, postgres, redis),
  donc Docker collecte déjà tous les journaux.
- Suffisant pour une supervision minimale demandée par le projet.

Commandes utiles :

```bash
docker compose logs                 # tous les services
docker compose logs -f              # suivi en temps réel
docker compose logs -f app proxy    # seulement certains services
docker compose logs --since 10m db  # dix dernières minutes
docker compose logs --tail 50 app   # 50 dernières lignes
```

En production, ajouter `-f docker-compose.yml -f docker-compose.prod.yml` à chaque commande.
