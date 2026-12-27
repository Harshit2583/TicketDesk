-- =============================================================================
-- Flyway Migration V1: Initial TicketDesk Schema
-- =============================================================================
-- Executed automatically by Spring Boot + Flyway on application startup.
-- Tables: tickets, comments (with optional parent for threaded notes), attachments.
-- =============================================================================

CREATE TABLE tickets (
    id              BIGSERIAL PRIMARY KEY,
    title           VARCHAR(200) NOT NULL,
    description     TEXT NOT NULL,
    category        VARCHAR(60) NOT NULL,
    priority        VARCHAR(20) NOT NULL,
    status          VARCHAR(20) NOT NULL DEFAULT 'OPEN',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT chk_tickets_status
        CHECK (status IN ('OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED')),
    CONSTRAINT chk_tickets_priority
        CHECK (priority IN ('LOW', 'MEDIUM', 'HIGH', 'CRITICAL'))
);

CREATE INDEX idx_tickets_status ON tickets (status);
CREATE INDEX idx_tickets_priority ON tickets (priority);
CREATE INDEX idx_tickets_category ON tickets (category);
CREATE INDEX idx_tickets_created_at ON tickets (created_at DESC);

CREATE TABLE comments (
    id                  BIGSERIAL PRIMARY KEY,
    ticket_id           BIGINT NOT NULL REFERENCES tickets (id) ON DELETE CASCADE,
    parent_comment_id   BIGINT NULL REFERENCES comments (id) ON DELETE CASCADE,
    author_name         VARCHAR(100) NOT NULL,
    body                TEXT NOT NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_comments_ticket_id ON comments (ticket_id, created_at ASC);
CREATE INDEX idx_comments_parent_id ON comments (parent_comment_id);

CREATE TABLE attachments (
    id              BIGSERIAL PRIMARY KEY,
    ticket_id       BIGINT NOT NULL REFERENCES tickets (id) ON DELETE CASCADE,
    filename        VARCHAR(255) NOT NULL,
    content_type    VARCHAR(120) NOT NULL,
    file_size       BIGINT NOT NULL,
    s3_key          VARCHAR(512) NOT NULL UNIQUE,
    thumbnail_key   VARCHAR(512) NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT chk_attachments_file_size CHECK (file_size >= 0)
);

CREATE INDEX idx_attachments_ticket_id ON attachments (ticket_id, created_at ASC);
