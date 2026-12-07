-- Expert Bot application schema (PostgreSQL 16 + pgvector).
-- Runs automatically the first time the PostgreSQL container starts with an empty volume.
-- Safe to run again: every statement is idempotent.

CREATE EXTENSION IF NOT EXISTS vector;

-- Where each user is in each bot's conversation.
CREATE TABLE IF NOT EXISTS user_state (
    bot          text        NOT NULL,              -- 'expert' or 'asker'
    chat_id      bigint      NOT NULL,              -- Telegram chat id
    stage        text        NOT NULL,              -- awaiting_name | awaiting_topic | interviewing | choosing | asking
    temp_name    text,                              -- expert name until the expertise record exists
    knowledge_id integer,                           -- expertise being recorded or queried
    updated_at   timestamptz DEFAULT now(),
    PRIMARY KEY (bot, chat_id)
);

-- One row per documented expertise.
CREATE TABLE IF NOT EXISTS knowledge (
    id             serial PRIMARY KEY,
    expert_chat_id bigint NOT NULL,
    expert_name    text   NOT NULL,
    topic          text   NOT NULL,
    summary        text,                            -- short description + search keywords
    sop            text,                            -- full structured guide
    status         text   DEFAULT 'interviewing',   -- 'ready' once the guide is written
    created_at     timestamptz DEFAULT now(),
    updated_at     timestamptz DEFAULT now()
);

-- Interview memory used by the n8n Postgres Chat Memory node (session_id = 'knowledge_<id>').
CREATE TABLE IF NOT EXISTS n8n_chat_histories (
    id         serial PRIMARY KEY,
    session_id varchar(255) NOT NULL,
    message    jsonb        NOT NULL
);

-- Embedded chunks of each guide, used by the n8n PGVector Store node.
CREATE TABLE IF NOT EXISTS n8n_vectors (
    id        uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    text      text,
    metadata  jsonb,                                -- knowledge_id, expert_name, topic
    embedding vector
);

-- Legacy message log (kept for compatibility).
CREATE TABLE IF NOT EXISTS interview_messages (
    id           serial PRIMARY KEY,
    knowledge_id integer REFERENCES knowledge(id) ON DELETE CASCADE,
    role         text NOT NULL,
    content      text NOT NULL,
    created_at   timestamptz DEFAULT now()
);
