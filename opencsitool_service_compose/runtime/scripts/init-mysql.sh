#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$runtime_root/.env.runtime"
sql_root="$runtime_root/source_checkout/sql"
seed_sql="$runtime_root/bootstrap/seed-opencsitool-minimal.sql"
baseline_sql="$sql_root/20260208_100100_init_project.sql"
baseline_name="$(basename "$baseline_sql")"

if [ ! -f "$env_file" ]; then
  echo ".env.runtime does not exist; run scripts/start-stack.sh first." >&2
  exit 1
fi
if [ ! -d "$sql_root" ]; then
  echo "Missing upstream SQL directory: $sql_root" >&2
  exit 1
fi
if [ ! -f "$baseline_sql" ]; then
  echo "Missing upstream baseline SQL: $baseline_sql" >&2
  exit 1
fi
if [ ! -f "$seed_sql" ]; then
  echo "Missing BrainAFK seed SQL: $seed_sql" >&2
  exit 1
fi

env_get() {
  local key="$1"
  python3 - "$env_file" "$key" <<'PY'
from pathlib import Path
import sys

env_path = Path(sys.argv[1])
key = sys.argv[2]
value = ""
for raw_line in env_path.read_text(encoding="utf-8").splitlines():
    line = raw_line.strip()
    if not line or line.startswith("#") or "=" not in line:
        continue
    current_key, current_value = line.split("=", 1)
    if current_key == key:
        value = current_value
print(value)
PY
}

project="$(env_get COMPOSE_PROJECT_NAME)"
compose=(
  docker compose
  --env-file "$env_file"
  -p "$project"
  -f "$runtime_root/compose.yaml"
)

mysql_exec() {
  "${compose[@]}" exec -T mysql sh -lc \
    'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" opencsitool_db' <<<"$1"
}

wait_for_mysql() {
  for _ in $(seq 1 90); do
    if "${compose[@]}" exec -T mysql sh -lc \
      'mysqladmin ping -h 127.0.0.1 -uroot -p"$MYSQL_ROOT_PASSWORD" --silent' >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  echo "MySQL did not become ready in time." >&2
  return 1
}

run_sql_file() {
  local sql_file="$1"
  echo "[bootstrap:mysql] applying $(basename "$sql_file")"
  if ! "${compose[@]}" exec -T mysql sh -lc \
    'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" opencsitool_db' <"$sql_file"; then
    echo "[bootstrap:mysql] failed: $(basename "$sql_file")" >&2
    return 1
  fi
}

is_core_sql() {
  local sql_name="$1"
  case "$sql_name" in
    20260302_200000_add_market_repo.sql|\
    20260303_154300__alter_user.sql|\
    20260304_092200_drop_index_from_market_repo.sql|\
    20260304_111100_alter_user_email.sql|\
    20260304_150000_add_platform_fields_to_market_repo.sql|\
    20260304_160000_add_file_name_to_market_repo.sql|\
    20260305_103400_add_download_count_to_market_repo.sql|\
    20260305_110200_create_table_favorite.sql|\
    20260305_113400_add_employee_id_to_user.sql|\
    20260305_120000_create_dimension_tables.sql|\
    20260306_120000_add_version_fields.sql|\
    20260309_164000_add_version_description_field.sql|\
    20260310_add_status_to_market_repo.sql|\
    20260311_120000_create_table_wishlist.sql|\
    20260311_120100_create_table_wishlist_like.sql|\
    20260311_add_type_last_one_status_index.sql|\
    20260317_162700_create_table_comment.sql|\
    20260317_163000_create_table_like.sql|\
    20260319_100000_create_points_change_record.sql|\
    20260319_110000_create_points.sql|\
    20260320_100900_add_last_publish_time_to_market_repo.sql|\
    20260321_add_operator_id_to_points_change_record.sql|\
    20260321_alter_status_to_points_change_record.sql|\
    20260325_101500_alter_comment_collate.sql|\
    20260325_104453_add_skill_type_to_market_repo.sql|\
    20260325_120000_alter_three_party_user_info_add_gitcode_refresh_token.sql|\
    20260326_100000_add_avatar_url_to_user.sql|\
    20260326_150000_add_is_quality_to_comment.sql|\
    20260327_horizontal_dimension_add_second_level.sql|\
    20260331_150000_drop_horizontal_dimension_constraints.sql|\
    20260403_153201_add_skill_data_to_market_repo.sql|\
    20260413_120000_add_security_scan_status_to_market_repo.sql|\
    20260414_110000_replace_security_scan_composite_score_with_security_scan_time.sql|\
    20260417_111100_add_no_auth_user_to_user.sql|\
    20260417_120000_add_risk_acceptance_to_market_repo.sql|\
    20260417_add_auto_sync_to_market_repo.sql|\
    20260417_add_sync_repo_config.sql|\
    20260418_104000_add_last_sync_time_to_sync_repo_config.sql|\
    20260418_104500_alter_sync_repo_config_description_length.sql|\
    20260423_100000_add_sync_detail_to_sync_repo_config.sql|\
    20260425_095800_add_skill_md_content_to_market_repo.sql|\
    20260511_120000_migrate_task_queue.sql|\
    20260512_093406_create_table_skill_duplicate.sql|\
    20260512_155601_add_first_id_to_skill_duplicate.sql|\
    20260512_160000_drop_duplicate_description_from_skill_duplicate.sql|\
    20260512_170000_add_task_type_and_operator_id_to_task_queue.sql|\
    20260521_100000_add_is_system_to_user.sql|\
    20260521_144800_alter_token_add_creator_updater.sql|\
    20260521_145700_alter_token_add_is_deleted.sql|\
    20260525_000000_add_sync_mode_to_sync_repo_config.sql|\
    20260525_160700_alter_code_access_token_add_repo_type.sql|\
    20260526_000000_add_sync_repo_config_id_to_market_repo.sql|\
    20260526_100000_alter_sync_repo_config_add_code_access_token_id.sql|\
    20260526_140800_alter_code_access_token_add_thre_party_account_id.sql|\
    20260601_100000_create_organization_operation_log.sql|\
    20260601_101000_create_code_access_token_operation_log.sql|\
    20260617_000000_add_self_evolved.sql)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

marker_query=$'SELECT 1\nFROM information_schema.tables\nWHERE table_schema = '\''opencsitool_db'\''\n  AND table_name = '\''brainafk_bootstrap_state'\''\nLIMIT 1;'

wait_for_mysql

if mysql_exec "$marker_query" | grep -q '^1$'; then
  echo "[bootstrap:mysql] bootstrap_state marker already present, skipping schema and seed."
  exit 0
fi

bootstrap_started_at="$(date +%s)"
echo "[bootstrap:mysql] bootstrapping OpenCSITool schema and seed data"

run_sql_file "$baseline_sql"
while IFS= read -r sql_file; do
  sql_name="$(basename "$sql_file")"
  if [ "$sql_file" = "$baseline_sql" ]; then
    continue
  fi
  if [[ "$sql_name" < "$baseline_name" ]]; then
    continue
  fi
  if ! is_core_sql "$sql_name"; then
    echo "[bootstrap:mysql] skipping non-core migration $(basename "$sql_file")"
    continue
  fi
  run_sql_file "$sql_file"
done < <(find "$sql_root" -maxdepth 1 -type f -name '*.sql' | sort)

run_sql_file "$seed_sql"

mysql_exec $'CREATE TABLE IF NOT EXISTS `brainafk_bootstrap_state` (\n  `id` int NOT NULL AUTO_INCREMENT,\n  `bootstrap_name` varchar(128) NOT NULL,\n  `bootstrap_version` varchar(64) NOT NULL,\n  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,\n  PRIMARY KEY (`id`),\n  UNIQUE KEY `uk_bootstrap_name` (`bootstrap_name`)\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;'
mysql_exec $'INSERT INTO `brainafk_bootstrap_state` (`bootstrap_name`, `bootstrap_version`)\nVALUES (\'opencsitool_minimal_seed\', \'2026-06-15\')\nON DUPLICATE KEY UPDATE `bootstrap_version` = VALUES(`bootstrap_version`);'

bootstrap_finished_at="$(date +%s)"
echo "[bootstrap:mysql] bootstrap complete in $((bootstrap_finished_at - bootstrap_started_at))s"
