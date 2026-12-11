CREATE TABLE IF NOT EXISTS triage_settings (
    id INTEGER PRIMARY KEY,
    auto_update_enabled BOOLEAN NOT NULL DEFAULT TRUE
);

ALTER TABLE triage_settings
    ADD COLUMN IF NOT EXISTS auto_update_enabled BOOLEAN NOT NULL DEFAULT TRUE;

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
    manual_status VARCHAR(20) NOT NULL DEFAULT 'AUTO_PENDING',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE user_inquiries
    ADD COLUMN IF NOT EXISTS manual_status VARCHAR(20) NOT NULL DEFAULT 'AUTO_PENDING';
UPDATE user_inquiries
SET manual_status = CASE
    WHEN triage_label = 'needs-owner-approval' THEN 'UNUPDATED'
    ELSE 'AUTO_PENDING'
END
WHERE manual_status IS NULL
   OR manual_status = ''
   OR (manual_status = 'AUTO_PENDING' AND triage_label = 'needs-owner-approval');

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
