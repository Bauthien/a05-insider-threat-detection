-- =============================================================================
-- ĐỀ TÀI A05: DATAWATCH – INSIDER RISK MONITORING DSS
-- Script 01: Khởi tạo CSDL PostgreSQL 17 & Kích hoạt PostGIS Extensions
-- =============================================================================

-- 1. Tạo database (chạy từ database 'postgres' với quyền superuser):
-- CREATE DATABASE a05_datawatch_db
--     WITH OWNER = postgres
--     ENCODING = 'UTF8'
--     TEMPLATE = template0;

-- 2. Sau khi kết nối vào a05_datawatch_db (\c a05_datawatch_db), kích hoạt các extension:
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS postgis_topology;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Kiểm tra phiên bản PostGIS đã kích hoạt:
SELECT PostGIS_Full_Version();

