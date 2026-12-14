-- Jalan otomatis HANYA saat data dir Postgres masih kosong (init pertama).
-- Untuk data lama, install.sh menjalankan perintah yang sama.
CREATE EXTENSION IF NOT EXISTS vector;
