-- =============================================================================
-- Migration: 20261113000002_create_idempotency_keys.sql
-- Description: Create idempotency_keys table for safe HTTP POST deduplication
-- Status: STATIC_REVIEW_ONLY — NOT_EXECUTED on Supabase Cloud (TASK-DB-04B)
-- Safety: Non-breaking — adds new table, does NOT modify existing tables
-- Author: TASK-DB-04B / InventoryAssistant Smart WMS
-- =============================================================================

-- ── Create idempotency_keys table ────────────────────────────────────────────
-- Tracks HTTP request fingerprints to prevent duplicate side-effects on
-- non-idempotent POST endpoints (order creation, stock updates, etc.).
-- Records are expired and cleaned up based on expires_at.

CREATE TABLE IF NOT EXISTS public.idempotency_keys (
  key               text        NOT NULL,
  user_id           uuid        NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  http_method       text        NOT NULL,
  request_path      text        NOT NULL,
  request_hash      text        NOT NULL,
  processing_status text        NOT NULL DEFAULT 'processing'
                                CONSTRAINT idempotency_keys_status_check
                                  CHECK (processing_status IN ('processing', 'completed', 'failed')),
  status_code       integer     NULL,
  response          jsonb       NULL,
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now(),
  expires_at        timestamptz NULL,
  PRIMARY KEY (key)
);

COMMENT ON TABLE  public.idempotency_keys                   IS 'HTTP request deduplication registry';
COMMENT ON COLUMN public.idempotency_keys.key               IS 'Client-supplied idempotency key (UUID or opaque string)';
COMMENT ON COLUMN public.idempotency_keys.request_hash      IS 'SHA-256 of method + path + body for collision detection';
COMMENT ON COLUMN public.idempotency_keys.processing_status IS 'processing | completed | failed';
COMMENT ON COLUMN public.idempotency_keys.expires_at        IS 'TTL for cleanup; NULL = never expires';

-- ── Indexes ───────────────────────────────────────────────────────────────────
-- user_id: scope lookups to a single user's keys
-- expires_at: efficient TTL-based cleanup queries (WHERE expires_at < now())

CREATE INDEX IF NOT EXISTS idempotency_keys_user_id_idx
  ON public.idempotency_keys (user_id);

CREATE INDEX IF NOT EXISTS idempotency_keys_expires_at_idx
  ON public.idempotency_keys (expires_at)
  WHERE expires_at IS NOT NULL;

-- ── Row Level Security ────────────────────────────────────────────────────────
-- Enable RLS. Actual policies are defined in migration 20261113000005.
-- Backend writes via service_role (bypasses RLS).

ALTER TABLE public.idempotency_keys ENABLE ROW LEVEL SECURITY;
