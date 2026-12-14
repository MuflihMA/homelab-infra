#!/usr/bin/env bash
# Cek port & status container homelab. Port dibaca dari .env kalau ada.
cd "$(dirname "$0")"
[[ -f .env ]] && { set -a; source .env; set +a; }

HOST="${1:-localhost}"

check_port() {
  local name=$1 port=$2
  if nc -z -w 2 "$HOST" "$port" &>/dev/null; then
    printf "✅ %-22s %s:%s\n" "$name" "$HOST" "$port"
  else
    printf "❌ %-22s %s:%s NOT reachable\n" "$name" "$HOST" "$port"
  fi
}

echo "=== Checking Services ($HOST) ==="
check_port "PostgreSQL"          "${POSTGRES_PORT:-5432}"
check_port "RabbitMQ AMQP"       "${RABBITMQ_AMQP_PORT:-5672}"
check_port "RabbitMQ Management" "${RABBITMQ_MANAGEMENT_PORT:-15672}"
check_port "Redis"               "${REDIS_PORT:-6379}"
check_port "MQTT (EMQX)"         "${MQTT_PORT:-1883}"
check_port "MQTT WebSocket"      "${MQTT_WS_PORT:-8083}"
check_port "EMQX Dashboard"      "${EMQX_DASHBOARD_PORT:-18083}"
check_port "MediaMTX RTSP"       "${MEDIAMTX_PORT:-8554}"
check_port "MediaMTX RTMP"       "${MEDIAMTX_RTMP_PORT:-1935}"
check_port "MediaMTX HLS"        "${MEDIAMTX_HLS_PORT:-8888}"
check_port "MediaMTX WebRTC"     "${MEDIAMTX_WEBRTC_PORT:-8889}"
check_port "MediaMTX API"        "${MEDIAMTX_API_PORT:-9997}"       # cuma 127.0.0.1
check_port "MediaMTX Playback"   "${MEDIAMTX_PLAYBACK_PORT:-9996}"  # cuma 127.0.0.1
check_port "ClickHouse HTTP"     "${CLICKHOUSE_HTTP_PORT:-8123}"
check_port "ClickHouse Native"   "${CLICKHOUSE_NATIVE_PORT:-9000}"

echo
echo "=== Extra checks ==="
DOCKER="docker"; docker info >/dev/null 2>&1 || DOCKER="sudo docker"

if $DOCKER compose exec -T postgresql psql -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" -tAc \
     "SELECT extversion FROM pg_extension WHERE extname='vector'" 2>/dev/null | grep -q .; then
  echo "✅ pgvector extension aktif"
else
  echo "❌ pgvector belum aktif (jalankan ./install.sh)"
fi

if command -v duckdb >/dev/null; then
  echo "✅ DuckDB CLI $(duckdb --version | awk '{print $1}')"
else
  echo "❌ DuckDB CLI belum terinstall"
fi

echo
echo "=== Docker Containers ==="
$DOCKER compose ps --format "table {{.Name}}\t{{.Status}}"
