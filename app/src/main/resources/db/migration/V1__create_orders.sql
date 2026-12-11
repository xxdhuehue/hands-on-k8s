-- V1: orders table. Flyway owns the schema; Hibernate runs with ddl-auto=none.
CREATE TABLE IF NOT EXISTS orders (
    id          VARCHAR(36)   PRIMARY KEY,
    customer_id VARCHAR(255)  NOT NULL,
    product     VARCHAR(255)  NOT NULL,
    amount      NUMERIC(12,2) NOT NULL,
    status      VARCHAR(32)   NOT NULL,
    created_at  TIMESTAMPTZ   NOT NULL
);
