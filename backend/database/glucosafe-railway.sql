-- ============================================================
--  GlucoSafe — SQL Schema (Railway Compatible)
--  Database   : MySQL (Railway default database: 'railway')
--  Encoding   : utf8mb4
--  Dibuat     : 2026
-- ============================================================

CREATE DATABASE IF NOT EXISTS railway
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE railway;

-- ------------------------------------------------------------
-- 1. TABEL users
--    Menyimpan akun pengguna (login, register, profil, & FCM)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
  id          INT UNSIGNED    NOT NULL AUTO_INCREMENT,
  name        VARCHAR(100)    NOT NULL,
  email       VARCHAR(150)    NOT NULL,
  password    VARCHAR(255)    NOT NULL,          -- bcrypt hash
  photo_url   VARCHAR(255)    DEFAULT NULL,
  fcm_token   VARCHAR(512)    DEFAULT NULL,
  created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                ON UPDATE CURRENT_TIMESTAMP,

  PRIMARY KEY (id),
  UNIQUE  KEY uq_users_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 2. TABEL screening_results
--    Menyimpan setiap hasil skrining yang dilakukan pengguna.
--    15 fitur BRFSS 2015 + BMI + hasil prediksi ML.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS screening_results (
  id          INT UNSIGNED    NOT NULL AUTO_INCREMENT,
  user_id     INT UNSIGNED    NOT NULL,
  created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,

  -- Hasil prediksi dari ML API
  risk_percent  DECIMAL(5,2)  NOT NULL COMMENT 'Persentase risiko diabetes 0-100',
  risk_label    ENUM('Rendah','Sedang','Tinggi') NOT NULL,

  -- Step 1: Data Diri
  sex         TINYINT(1)      NOT NULL COMMENT '0=Perempuan, 1=Laki-laki',
  age         TINYINT         NOT NULL COMMENT 'Kode usia 1-13 (BRFSS)',
  height_cm   DECIMAL(5,2)    NOT NULL COMMENT 'Tinggi badan (cm)',
  weight_kg   DECIMAL(5,2)    NOT NULL COMMENT 'Berat badan (kg)',
  bmi         DECIMAL(4,1)    NOT NULL COMMENT 'BMI = weight / (height_m^2)',

  -- Step 2: Riwayat Kesehatan (0=Tidak, 1=Ya)
  high_bp           TINYINT(1) NOT NULL COMMENT 'Tekanan darah tinggi',
  high_chol         TINYINT(1) NOT NULL COMMENT 'Kolesterol tinggi',
  stroke            TINYINT(1) NOT NULL COMMENT 'Riwayat stroke',
  heart_disease     TINYINT(1) NOT NULL COMMENT 'Riwayat penyakit jantung',
  diff_walk         TINYINT(1) NOT NULL COMMENT 'Kesulitan berjalan/naik tangga',

  -- Step 3: Kebiasaan Sehari-hari (0=Tidak, 1=Ya)
  smoker            TINYINT(1) NOT NULL COMMENT 'Pernah merokok >=100 batang seumur hidup',
  phys_activity     TINYINT(1) NOT NULL COMMENT 'Aktivitas fisik 30 hari terakhir',
  fruits            TINYINT(1) NOT NULL COMMENT 'Konsumsi buah >=1x per hari',
  veggies           TINYINT(1) NOT NULL COMMENT 'Konsumsi sayuran >=1x per hari',

  -- Step 4: Kondisi Umum
  gen_hlth    TINYINT         NOT NULL COMMENT 'Kondisi kesehatan umum 1(Sangat Baik)-5(Buruk)',
  ment_hlth   TINYINT         NOT NULL COMMENT 'Jumlah hari buruk mental 0-30',
  phys_hlth   TINYINT         NOT NULL COMMENT 'Jumlah hari buruk fisik 0-30',

  PRIMARY KEY (id),
  CONSTRAINT fk_results_user
    FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE CASCADE ON UPDATE CASCADE,

  INDEX idx_results_user_id   (user_id),
  INDEX idx_results_created   (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 3. TABEL recommendations
--    Rekomendasi yang dihasilkan per skrining.
--    Diisi dari backend berdasarkan risk_label & fitur.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS recommendations (
  id          INT UNSIGNED    NOT NULL AUTO_INCREMENT,
  result_id   INT UNSIGNED    NOT NULL,
  category    VARCHAR(50)     NOT NULL COMMENT 'Nutrisi | Aktivitas Fisik | Pemeriksaan | Gaya Hidup | Kesehatan',
  title       VARCHAR(150)    NOT NULL,
  description TEXT            NOT NULL,

  PRIMARY KEY (id),
  CONSTRAINT fk_rec_result
    FOREIGN KEY (result_id) REFERENCES screening_results(id)
    ON DELETE CASCADE ON UPDATE CASCADE,

  INDEX idx_rec_result_id (result_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 4. TABEL admin_users
--    Akun khusus 5 administrator portal web-flask GlucoSafe.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS admin_users (
  id            INT UNSIGNED    NOT NULL AUTO_INCREMENT,
  username      VARCHAR(64)     NOT NULL,
  full_name     VARCHAR(120)    NOT NULL,
  email         VARCHAR(150)    NOT NULL,
  password_hash VARCHAR(255)    NOT NULL,
  role          VARCHAR(32)     NOT NULL DEFAULT 'admin',
  is_active     TINYINT(1)      NOT NULL DEFAULT 1,
  last_login_at DATETIME        DEFAULT NULL,
  created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                  ON UPDATE CURRENT_TIMESTAMP,

  PRIMARY KEY (id),
  UNIQUE  KEY uq_admin_username (username),
  UNIQUE  KEY uq_admin_email    (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 5. TABEL prediction_logs
--    Telemetri inferensi model ML (Workbench, API Mobile, Batch).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS prediction_logs (
  id            INT UNSIGNED    NOT NULL AUTO_INCREMENT,
  created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  source        VARCHAR(32)     NOT NULL DEFAULT 'workbench',
  admin_id      INT UNSIGNED    DEFAULT NULL,
  actor_name    VARCHAR(120)    DEFAULT NULL,
  user_id       INT UNSIGNED    DEFAULT NULL,
  model_version VARCHAR(64)     NOT NULL,
  algorithm     VARCHAR(120)    DEFAULT NULL,
  risk_percent  DECIMAL(5,2)    DEFAULT NULL,
  risk_label    VARCHAR(32)     NOT NULL,
  bmi           DECIMAL(5,1)    DEFAULT NULL,
  age           TINYINT         DEFAULT NULL,
  sex           TINYINT(1)      DEFAULT NULL,
  high_bp       TINYINT(1)      DEFAULT NULL,
  high_chol     TINYINT(1)      DEFAULT NULL,
  gen_hlth      TINYINT         DEFAULT NULL,
  input_summary VARCHAR(255)    NOT NULL,
  latency_ms    DECIMAL(8,2)    NOT NULL DEFAULT 0.00,
  client_ip     VARCHAR(64)     DEFAULT NULL,

  PRIMARY KEY (id),
  INDEX idx_pred_logs_created (created_at),
  INDEX idx_pred_logs_label   (risk_label),
  INDEX idx_pred_logs_source  (source)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 6. TABEL model_registry
--    Daftar versi model ML GlucoSafe & metrik evaluasi nyata.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS model_registry (
  id               INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  version          VARCHAR(64)   NOT NULL,
  algorithm        VARCHAR(120)  NOT NULL,
  artifact_dir     VARCHAR(255)  DEFAULT NULL,
  is_active        TINYINT(1)    NOT NULL DEFAULT 0,
  is_deployable    TINYINT(1)    NOT NULL DEFAULT 0,
  accuracy         DECIMAL(6,4)  DEFAULT NULL,
  precision_score  DECIMAL(6,4)  DEFAULT NULL,
  recall_score     DECIMAL(6,4)  DEFAULT NULL,
  f1_score         DECIMAL(6,4)  DEFAULT NULL,
  roc_auc          DECIMAL(6,4)  DEFAULT NULL,
  threshold_medium DECIMAL(5,2)  DEFAULT 20.00,
  threshold_high   DECIMAL(5,2)  DEFAULT 45.00,
  training_samples INT UNSIGNED  DEFAULT 50557,
  notes            VARCHAR(255)  DEFAULT NULL,
  created_at       DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,

  PRIMARY KEY (id),
  UNIQUE  KEY uq_model_version (version)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 7. TABEL audit_logs
--    Jejak audit aktivitas administrator dan sistem ML.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS audit_logs (
  id          INT UNSIGNED    NOT NULL AUTO_INCREMENT,
  created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  admin_id    INT UNSIGNED    DEFAULT NULL,
  admin_name  VARCHAR(120)    NOT NULL,
  action      VARCHAR(64)     NOT NULL,
  target      VARCHAR(120)    DEFAULT NULL,
  detail      VARCHAR(255)    DEFAULT NULL,
  client_ip   VARCHAR(64)     DEFAULT NULL,
  status      VARCHAR(32)     NOT NULL DEFAULT 'SUCCESS',

  PRIMARY KEY (id),
  INDEX idx_audit_created (created_at),
  INDEX idx_audit_action  (action),
  INDEX idx_audit_admin   (admin_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ------------------------------------------------------------
-- 8. TABEL dataset_batches
--    Riwayat pengolahan batch CSV di Dataset Manager.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dataset_batches (
  id                INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  created_at        DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  admin_id          INT UNSIGNED  DEFAULT NULL,
  admin_name        VARCHAR(120)  NOT NULL,
  filename          VARCHAR(255)  NOT NULL,
  total_rows        INT UNSIGNED  NOT NULL DEFAULT 0,
  valid_count       INT UNSIGNED  NOT NULL DEFAULT 0,
  invalid_count     INT UNSIGNED  NOT NULL DEFAULT 0,
  saved_to_db_count INT UNSIGNED  NOT NULL DEFAULT 0,
  model_version     VARCHAR(64)   DEFAULT NULL,
  duration_ms       DECIMAL(10,2) NOT NULL DEFAULT 0.00,
  result_token      VARCHAR(64)   DEFAULT NULL,
  result_file_path  VARCHAR(500)  DEFAULT NULL,

  PRIMARY KEY (id),
  INDEX idx_batches_created (created_at),
  INDEX idx_batches_token   (result_token)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
