CREATE TABLE IF NOT EXISTS triage_settings (
    id INTEGER PRIMARY KEY,
    auto_update_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    allow_bug_report BOOLEAN NOT NULL DEFAULT TRUE,
    allow_ui_change BOOLEAN NOT NULL DEFAULT FALSE,
    allow_feature_request BOOLEAN NOT NULL DEFAULT FALSE,
    allow_general_inquiry BOOLEAN NOT NULL DEFAULT FALSE,
    scope_calendar BOOLEAN NOT NULL DEFAULT TRUE,
    scope_todo BOOLEAN NOT NULL DEFAULT TRUE,
    scope_payroll BOOLEAN NOT NULL DEFAULT TRUE,
    scope_settings BOOLEAN NOT NULL DEFAULT FALSE,
    exclude_account_support BOOLEAN NOT NULL DEFAULT TRUE,
    min_subject_length INTEGER NOT NULL DEFAULT 5,
    min_details_length INTEGER NOT NULL DEFAULT 20,
    custom_rules TEXT NOT NULL DEFAULT '[]'
);

ALTER TABLE triage_settings
    ADD COLUMN IF NOT EXISTS custom_rules TEXT NOT NULL DEFAULT '[]';
ALTER TABLE triage_settings
    ALTER COLUMN custom_rules DROP DEFAULT;
ALTER TABLE triage_settings
    ALTER COLUMN custom_rules TYPE TEXT USING COALESCE(custom_rules::text, '[]');
UPDATE triage_settings SET custom_rules = '[]' WHERE custom_rules IS NULL;
ALTER TABLE triage_settings
    ALTER COLUMN custom_rules SET DEFAULT '[]';
ALTER TABLE triage_settings
    ALTER COLUMN custom_rules SET NOT NULL;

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
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
