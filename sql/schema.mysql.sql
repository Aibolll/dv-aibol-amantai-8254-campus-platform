-- Career Fair Booths (dv-aibol-amantai-8254): application schema.
-- Run as `admin` (the only account with DDL). The app runs as `app_rw` (DML only):
-- SQLAlchemy create_all() sees the existing table and issues no DDL.
-- Columns match app/db.py (class Booth).
CREATE TABLE IF NOT EXISTS booths (
  id              INT          NOT NULL AUTO_INCREMENT,
  company         VARCHAR(200) NOT NULL,
  booth_number    VARCHAR(20)  NOT NULL,
  description     TEXT         NOT NULL,
  created_at      DATETIME     NOT NULL,
  attachment_key  VARCHAR(300) NULL,
  attachment_name VARCHAR(200) NULL,
  attachment_type VARCHAR(100) NULL,
  PRIMARY KEY (id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;
