INSERT INTO `user` (
  `id`,
  `user_name`,
  `create_time`,
  `delete_flag`,
  `delete_date`,
  `last_login_time`,
  `current_login_time`,
  `current_login_ip`,
  `last_login_ip`,
  `current_login_platform`,
  `last_login_platform`,
  `current_organization_id`,
  `current_role_view`,
  `avatar_url`,
  `employee_id`,
  `is_system`
) VALUES (
  'brainafk-opencsi-user-0001',
  'BrainAFK Standalone User',
  '2026-06-15 00:00:00',
  0,
  NULL,
  '2026-06-15 00:00:00',
  '2026-06-15 00:00:00',
  '127.0.0.1',
  '127.0.0.1',
  'gitcode',
  'gitcode',
  '44415ca3f95c4f8aabce4f7ce7140c62',
  'ADMIN',
  'https://example.invalid/brainafk-opencsi-user.png',
  'brainafk-standalone',
  0
) ON DUPLICATE KEY UPDATE
  `user_name` = VALUES(`user_name`),
  `current_organization_id` = VALUES(`current_organization_id`),
  `current_role_view` = VALUES(`current_role_view`),
  `current_login_time` = VALUES(`current_login_time`),
  `current_login_ip` = VALUES(`current_login_ip`),
  `last_login_platform` = VALUES(`last_login_platform`);

INSERT INTO `user_email` (
  `id`,
  `user_id`,
  `user_email`,
  `user_origin_email`,
  `create_time`,
  `update_time`
) VALUES (
  900001,
  'brainafk-opencsi-user-0001',
  'brainafk.opencsi@example.com',
  'brainafk.opencsi@example.com',
  '2026-06-15 00:00:00',
  '2026-06-15 00:00:00'
) ON DUPLICATE KEY UPDATE
  `user_email` = VALUES(`user_email`),
  `user_origin_email` = VALUES(`user_origin_email`),
  `update_time` = VALUES(`update_time`);

INSERT INTO `three_party_user_info` (
  `id`,
  `account_id`,
  `account_login`,
  `account_name`,
  `account_platform`,
  `user_id`,
  `create_time`,
  `update_time`,
  `access_token`,
  `refresh_token`,
  `access_token_expire_time`,
  `refresh_token_expire_time`
) VALUES (
  900001,
  'brainafk-gitcode-account',
  'brainafk-opencsi',
  'BrainAFK OpenCSI',
  'gitcode',
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00',
  '2026-06-15 00:00:00',
  'brainafk-gitcode-access-token',
  'brainafk-gitcode-refresh-token',
  '2030-01-01 00:00:00',
  '2030-01-01 00:00:00'
) ON DUPLICATE KEY UPDATE
  `account_login` = VALUES(`account_login`),
  `account_name` = VALUES(`account_name`),
  `user_id` = VALUES(`user_id`),
  `access_token` = VALUES(`access_token`),
  `refresh_token` = VALUES(`refresh_token`),
  `access_token_expire_time` = VALUES(`access_token_expire_time`),
  `refresh_token_expire_time` = VALUES(`refresh_token_expire_time`);

INSERT INTO `points` (
  `id`,
  `user_id`,
  `points`,
  `create_time`,
  `update_time`
) VALUES (
  900001,
  'brainafk-opencsi-user-0001',
  1337.00,
  '2026-06-15 00:00:00',
  '2026-06-15 00:00:00'
) ON DUPLICATE KEY UPDATE
  `points` = VALUES(`points`),
  `update_time` = VALUES(`update_time`);

INSERT INTO `token` (
  `id`,
  `name`,
  `description`,
  `expire_date`,
  `user_id`,
  `creator_id`,
  `updater_id`,
  `create_date`,
  `update_date`,
  `is_deleted`
) VALUES (
  'brainafk-api-token-0001',
  'BrainAFK Standalone Token',
  'Deterministic seeded API token for standalone PoC replay.',
  '2030-01-01 00:00:00',
  'brainafk-opencsi-user-0001',
  'brainafk-opencsi-user-0001',
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00',
  '2026-06-15 00:00:00',
  0
) ON DUPLICATE KEY UPDATE
  `name` = VALUES(`name`),
  `description` = VALUES(`description`),
  `expire_date` = VALUES(`expire_date`),
  `user_id` = VALUES(`user_id`),
  `creator_id` = VALUES(`creator_id`),
  `updater_id` = VALUES(`updater_id`),
  `update_date` = VALUES(`update_date`),
  `is_deleted` = VALUES(`is_deleted`);

INSERT INTO `code_access_token` (
  `id`,
  `organization_id`,
  `token_name`,
  `token_value`,
  `repo_type`,
  `three_party_account_id`,
  `description`,
  `status`,
  `creator`,
  `updater`,
  `create_time`,
  `update_time`
) VALUES (
  900001,
  '44415ca3f95c4f8aabce4f7ce7140c62',
  'BrainAFK Seeded GitCode Token',
  'brainafk-code-access-token-value',
  'GITCODE',
  'brainafk-gitcode-account',
  'Deterministic seeded code access token for standalone PoC replay.',
  1,
  'brainafk-opencsi-user-0001',
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00',
  '2026-06-15 00:00:00'
) ON DUPLICATE KEY UPDATE
  `token_name` = VALUES(`token_name`),
  `token_value` = VALUES(`token_value`),
  `repo_type` = VALUES(`repo_type`),
  `three_party_account_id` = VALUES(`three_party_account_id`),
  `description` = VALUES(`description`),
  `status` = VALUES(`status`),
  `updater` = VALUES(`updater`),
  `update_time` = VALUES(`update_time`);

INSERT INTO `sync_repo_config` (
  `id`,
  `description`,
  `repository_url`,
  `sync_mode`,
  `code_access_token_id`,
  `creator`,
  `create_time`,
  `updater`,
  `update_time`
) VALUES (
  900001,
  'BrainAFK Seeded Sync Config',
  'https://gitcode.com/openCsiTool/seeded-private-repo',
  'MANUAL',
  900001,
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00',
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00'
) ON DUPLICATE KEY UPDATE
  `description` = VALUES(`description`),
  `repository_url` = VALUES(`repository_url`),
  `sync_mode` = VALUES(`sync_mode`),
  `code_access_token_id` = VALUES(`code_access_token_id`),
  `updater` = VALUES(`updater`),
  `update_time` = VALUES(`update_time`);

INSERT INTO `market_repo` (
  `id`,
  `type`,
  `display_type`,
  `name`,
  `description`,
  `repository_url`,
  `tags`,
  `creator`,
  `create_time`,
  `updater`,
  `update_time`,
  `download_count`,
  `last_one`,
  `first_id`,
  `version`,
  `total_download_count`,
  `status`,
  `skill_data`,
  `security_scan_status`,
  `security_scan_time`,
  `risk_acceptance_status`,
  `risk_acceptance_remark`,
  `auto_sync`,
  `sync_repo_config_id`
) VALUES (
  900001,
  'SKILL',
  'REPO',
  'BrainAFK Seeded Skill Repo',
  'Minimal seeded market repo for standalone PoC replay.',
  'https://gitcode.com/openCsiTool/seeded-skill-repo',
  'seeded,brainafk',
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00',
  'brainafk-opencsi-user-0001',
  '2026-06-15 00:00:00',
  7,
  1,
  900001,
  '1.0.0',
  7,
  'ONLINE',
  '[]',
  'COMPLETED',
  '2026-06-15 00:00:00',
  NULL,
  NULL,
  0,
  900001
) ON DUPLICATE KEY UPDATE
  `name` = VALUES(`name`),
  `description` = VALUES(`description`),
  `repository_url` = VALUES(`repository_url`),
  `tags` = VALUES(`tags`),
  `updater` = VALUES(`updater`),
  `update_time` = VALUES(`update_time`),
  `download_count` = VALUES(`download_count`),
  `status` = VALUES(`status`),
  `skill_data` = VALUES(`skill_data`),
  `security_scan_status` = VALUES(`security_scan_status`),
  `security_scan_time` = VALUES(`security_scan_time`),
  `risk_acceptance_status` = VALUES(`risk_acceptance_status`),
  `risk_acceptance_remark` = VALUES(`risk_acceptance_remark`),
  `sync_repo_config_id` = VALUES(`sync_repo_config_id`);
