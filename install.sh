#!/usr/bin/env bash
# Install / update semua service homelab.
#   ./install.sh            -> setup .env, folder data, pull image, up, enable pgvector, install DuckDB CLI
#   ./install.sh --no-duckdb
set -euo pipefail
cd "$(dirname "$0")"

INSTALL_DUCKDB=1
[[ "${1:-}" == "--no-duckdb" ]] && INSTALL_DUCKDB=0

SUDO=""
[[ $EUID -ne 0 ]] && command -v sudo >/dev/null && SUDO="sudo"

info() { echo -e "\033[1;34m==>\033[0m $*"; }
warn() { echo -e "\033[1;33m[!]\033[0m $*"; }

# ---- 1. Docker
if ! command -v docker >/dev/null; then
  info "Docker belum ada, install via get.docker.com"
  curl -fsSL https://get.docker.com | $SUDO sh
  $SUDO usermod -aG docker "$USER" || true
  warn "User '$USER' ditambah ke grup docker. Logout/login biar nggak perlu sudo."
fi
DOCKER="docker"
docker info >/dev/null 2>&1 || DOCKER="$SUDO docker"
$DOCKER compose version >/dev/null || { echo "docker compose plugin tidak ada"; exit 1; }

# ---- 2. .env
if [[ ! -f .env ]]; then
  cp .env.example .env
  chmod 600 .env
  warn ".env dibuat dari .env.example — GANTI password-nya lalu jalankan ulang script ini."
  exit 0
fi
if grep -q "change-me" .env; then
  warn ".env masih ada password default 'change-me-*'. Lanjut, tapi sebaiknya diganti."
fi
set -a; source .env; set +a

# ---- 3. Folder data
info "Bikin folder data"
mkdir -p data/{postgres,rabbitmq,redis,clickhouse,clickhouse-logs,duckdb} data/mediamtx/recordings

# Migrasi config MediaMTX lama (dulu ada di data/mediamtx/mediamtx.yml)
if [[ -f data/mediamtx/mediamtx.yml ]]; then
  warn "Config lama data/mediamtx/mediamtx.yml ditemukan. Sekarang yang dipakai config/mediamtx/mediamtx.yml."
  warn "Bandingkan: diff data/mediamtx/mediamtx.yml config/mediamtx/mediamtx.yml"
fi

# ---- 4. Up
info "Pull image"
$DOCKER compose pull
info "Start service"
$DOCKER compose up -d --remove-orphans

# ---- 5. pgvector (juga untuk data Postgres yang sudah ada sebelumnya)
info "Tunggu Postgres siap..."
for _ in $(seq 1 30); do
  $DOCKER compose exec -T postgresql pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB" >/dev/null 2>&1 && break
  sleep 2
done
$DOCKER compose exec -T postgresql psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 \
  -c "CREATE EXTENSION IF NOT EXISTS vector;" \
  -c "SELECT extname, extversion FROM pg_extension WHERE extname='vector';"

# ---- 6. DuckDB CLI (embedded, jalan di host — bukan service)
if [[ $INSTALL_DUCKDB -eq 1 ]]; then
  ver="${DUCKDB_VERSION:-latest}"
  case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo "Arsitektur $(uname -m) tidak didukung"; exit 1 ;;
  esac
  # "latest" -> cari tag-nya dulu, karena nama file beda antar versi
  if [[ "$ver" == "latest" ]]; then
    ver="$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/duckdb/duckdb/releases/latest)"
    ver="${ver##*/}"
  fi
  base="https://github.com/duckdb/duckdb/releases/download/${ver}"
  info "Install DuckDB CLI ($ver, $arch)"
  tmp="$(mktemp -d)"
  if [[ "$ver" == v1.* ]]; then
    curl -fsSL "$base/duckdb_cli-linux-${arch}.zip" -o "$tmp/duckdb.zip"
    python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$tmp/duckdb.zip" "$tmp"
  else
    # sejak v2.0: duckdb-cli-*.tar.gz
    curl -fsSL "$base/duckdb-cli-linux-${arch}.tar.gz" -o "$tmp/duckdb.tar.gz"
    tar -xzf "$tmp/duckdb.tar.gz" -C "$tmp"
  fi
  $SUDO install -m 0755 "$tmp/duckdb" /usr/local/bin/duckdb
  rm -rf "$tmp"
  duckdb --version
fi

echo
info "Selesai. Cek status: ./check_services.sh"
