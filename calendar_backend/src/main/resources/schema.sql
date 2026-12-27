CREATE TABLE IF NOT EXISTS triage_settings (
    id INTEGER PRIMARY KEY,
    auto_update_enabled BOOLEAN NOT NULL DEFAULT FALSE
);

ALTER TABLE triage_settings
    ADD COLUMN IF NOT EXISTS auto_update_enabled BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE triage_settings ALTER COLUMN auto_update_enabled SET DEFAULT FALSE;
UPDATE triage_settings SET auto_update_enabled = FALSE WHERE auto_update_enabled = TRUE;
ALTER TABLE triage_settings ADD COLUMN IF NOT EXISTS security_alerts_enabled BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE triage_settings ADD COLUMN IF NOT EXISTS security_alert_email VARCHAR(255) NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS security_alerts (
    id BIGSERIAL PRIMARY KEY,
    event_type VARCHAR(50) NOT NULL,
    severity VARCHAR(20) NOT NULL DEFAULT 'MEDIUM',
    summary VARCHAR(255) NOT NULL,
    resource_type VARCHAR(40),
    resource_id BIGINT,
    actor_user_id BIGINT,
    client_ip VARCHAR(64),
    http_method VARCHAR(10),
    endpoint_path VARCHAR(255),
    hit_count INTEGER NOT NULL DEFAULT 1,
    email_sent BOOLEAN NOT NULL DEFAULT FALSE,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO triage_settings (id) VALUES (1)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS user_inquiries (
    id BIGSERIAL PRIMARY KEY,
    subject TEXT NOT NULL,
    details TEXT NOT NULL,
    category VARCHAR(50) NOT NULL,
    triage_label VARCHAR(50) NOT NULL,
    triage_reason TEXT NOT NULL,
    github_issue_number INTEGER,
    status VARCHAR(10) NOT NULL DEFAULT 'OPEN',
    manual_status VARCHAR(20) NOT NULL DEFAULT 'UNUPDATED',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE user_inquiries
    ADD COLUMN IF NOT EXISTS manual_status VARCHAR(20) NOT NULL DEFAULT 'UNUPDATED';
ALTER TABLE user_inquiries ALTER COLUMN manual_status SET DEFAULT 'UNUPDATED';
UPDATE user_inquiries
SET manual_status = 'UNUPDATED'
WHERE manual_status IS NULL
   OR manual_status = ''
   OR manual_status IN ('AUTO_PENDING', 'AI_UPDATING');

CREATE TABLE IF NOT EXISTS push_subscriptions (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    endpoint TEXT NOT NULL UNIQUE,
    p256dh TEXT NOT NULL,
    auth TEXT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE IF EXISTS daily_events
    ADD COLUMN IF NOT EXISTS notified_at TIMESTAMP NULL;

CREATE TABLE IF NOT EXISTS user_event_types (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type_key VARCHAR(64) NOT NULL,
    name VARCHAR(32) NOT NULL,
    color_hex VARCHAR(7) NOT NULL,
    is_renamed BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_user_event_types_user_key UNIQUE (user_id, type_key)
);
CREATE INDEX IF NOT EXISTS idx_user_event_types_user_id ON user_event_types(user_id);
