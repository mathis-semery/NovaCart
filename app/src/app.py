import os

import psycopg2
import redis
from flask import Flask, jsonify

app = Flask(__name__)


def db_password():
    path = os.environ.get("DB_PASSWORD_FILE")
    if path:
        with open(path) as f:
            return f.read().strip()
    return os.environ["DB_PASSWORD"]


def get_db():
    return psycopg2.connect(
        host=os.environ.get("DB_HOST", "db"),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=db_password(),
    )


cache = redis.Redis(host=os.environ.get("CACHE_HOST", "cache"), port=6379)


@app.route("/")
def index():
    return "<h1>NovaCart</h1><p>Routes : /health, /visits</p>"


@app.route("/health")
def health():
    return jsonify(status="ok")


@app.route("/visits")
def visits():
    with get_db() as conn, conn.cursor() as cur:
        cur.execute("CREATE TABLE IF NOT EXISTS visits (id SERIAL PRIMARY KEY, at TIMESTAMP DEFAULT NOW())")
        cur.execute("INSERT INTO visits DEFAULT VALUES")
        cur.execute("SELECT COUNT(*) FROM visits")
        db_count = cur.fetchone()[0]
    cache_count = cache.incr("visits")
    return jsonify(db_visits=db_count, cache_visits=cache_count)
