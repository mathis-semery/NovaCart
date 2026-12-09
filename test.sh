#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

[ -f .env ] || { echo "Fichier .env manquant : cp .env.example .env"; exit 1; }
PORT=$(grep -E '^PROXY_PORT=' .env | cut -d= -f2 | tr -d '\r' || true)
URL="http://localhost:${PORT:-80}"

echo "==> Demarrage de la pile"
docker compose up -d --build --wait

echo "==> Test de /health"
curl -fsS "$URL/health" | grep -q '"ok"'
echo "OK : /health repond"

echo "==> Test d'ecriture en base de donnees (et dans le cache)"
BEFORE=$(curl -fsS "$URL/visits" | grep -o '"db_visits": *[0-9]*' | grep -o '[0-9]*$')
AFTER=$(curl -fsS "$URL/visits" | grep -o '"db_visits": *[0-9]*' | grep -o '[0-9]*$')
[ "$AFTER" -eq $((BEFORE + 1)) ]
echo "OK : ecriture en base ($BEFORE -> $AFTER visites)"

echo "==> Test de persistance : destruction et recreation des conteneurs"
docker compose down
docker compose up -d --wait
PERSISTED=$(curl -fsS "$URL/visits" | grep -o '"db_visits": *[0-9]*' | grep -o '[0-9]*$')
[ "$PERSISTED" -eq $((AFTER + 1)) ]
echo "OK : donnees conservees apres recreation ($AFTER -> $PERSISTED visites)"

echo "==> Arret de la pile"
docker compose down
echo "TOUS LES TESTS SONT PASSES"
