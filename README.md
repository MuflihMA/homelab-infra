# homelab-infra

Docker Compose untuk service homelab: PostgreSQL (+pgvector), RabbitMQ, EMQX (MQTT), Redis, MediaMTX, ClickHouse, plus DuckDB CLI di host.

## Install

```bash
cp .env.example .env    # lalu ganti semua password "change-me-*"
./install.sh            # pull image, up, aktifkan pgvector, install DuckDB CLI
./check_services.sh     # cek port, pgvector, DuckDB, status container
```

`./install.sh --no-duckdb` kalau nggak butuh DuckDB. Script yang sama dipakai buat update (pull image baru + recreate).

## Service

| Service | Port host → container | GUI / akses |
| --- | --- | --- |
| **PostgreSQL 15 + pgvector** | 5432 → 5432 | pgAdmin / DBeaver. Extension `vector` sudah di-enable di `POSTGRES_DB` |
| **RabbitMQ 3.13** | 5672 → 5672 (AMQP) <br> 15672 → 15672 (Management) | `http://localhost:15672` |
| **EMQX 5.8 (MQTT)** | 1883 → 1883 (MQTT) <br> 8083 → 8083 (MQTT/WebSocket) <br> 18083 → 18083 (Dashboard) | `http://localhost:18083` |
| **Redis 7** | 6379 → 6379 | RedisInsight. AOF persistence aktif |
| **MediaMTX** | 8554 (RTSP), 8000-8001/udp (RTP/RTCP), 1935 (RTMP), 8888 (HLS), 8889 (WebRTC), 8189 tcp+udp (WebRTC ICE), 8890/udp (SRT), 9997 (API, 127.0.0.1 saja), 9996 (playback, 127.0.0.1 saja), 9998 (metrics) | HLS: `http://localhost:8888/<path>` <br> WebRTC: `http://localhost:8889/<path>` |
| **ClickHouse 25.8 LTS** | 8123 → 8123 (HTTP) <br> 9000 → 9000 (Native) | `http://localhost:8123/play` |
| **DuckDB** | – (embedded, CLI di host) | `duckdb data/duckdb/homelab.duckdb` |

Semua port host bisa diganti di `.env`.

## Struktur

```
config/
  postgres/init/     # SQL init (CREATE EXTENSION vector) — jalan saat data dir kosong
  mediamtx/mediamtx.yml
  clickhouse/config.d/homelab.xml   # log level & TTL system log
data/                # volume (di-gitignore)
```

## Catatan

- **pgvector**: image `pgvector/pgvector:pg15` = postgres:15 + extension, data lama di `data/postgres` tetap bisa dipakai. Contoh:
  ```sql
  CREATE TABLE items (id bigserial PRIMARY KEY, embedding vector(512));
  CREATE INDEX ON items USING hnsw (embedding vector_cosine_ops);
  SELECT id FROM items ORDER BY embedding <=> '[...]' LIMIT 5;
  ```
- **MediaMTX WebRTC dari device lain**: isi `webrtcAdditionalHosts` di `config/mediamtx/mediamtx.yml` dengan IP LAN server, mis. `['192.168.1.10']`.
- **MediaMTX config** sekarang di `config/mediamtx/mediamtx.yml` (ke-track git). Kalau dulu punya `data/mediamtx/mediamtx.yml` custom, pindahkan path/kamera-nya ke file baru.
- **RabbitMQ** pakai `hostname: rabbitmq` tetap, biar data queue nggak "hilang" tiap container dibuat ulang.
- **EMQX** pakai named volume (`emqx_data`, `emqx_log`) untuk menghindari masalah permission bind mount. Password dashboard dari `.env` hanya berlaku saat pertama kali init.
- **DuckDB + service lain**:
  ```sql
  INSTALL postgres; LOAD postgres;
  ATTACH 'host=localhost user=admin password=... dbname=homelab' AS pg (TYPE postgres);
  SELECT * FROM read_csv('http://localhost:8123/?query=SELECT+1+FORMAT+CSV');
  ```
