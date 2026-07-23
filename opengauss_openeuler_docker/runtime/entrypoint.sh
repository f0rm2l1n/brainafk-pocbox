#!/usr/bin/env bash
set -Eeuo pipefail

export LANG="${LANG:-en_US.utf8}"
export LC_ALL="${LC_ALL:-en_US.utf8}"
export GAUSSHOME="${GAUSSHOME:-/opt/opengauss}"
export BINARYLIBS_ROOT="${BINARYLIBS_ROOT:-/opt/binarylibs}"
export OG_DATA_DIR="${OG_DATA_DIR:-/var/lib/opengauss/single_node}"
export OG_LOG_DIR="${OG_LOG_DIR:-/var/log/opengauss}"
export OG_PORT="${OG_PORT:-5432}"
export OG_NODENAME="${OG_NODENAME:-sgnode}"
export OG_RUN_USER="${OG_RUN_USER:-builder}"
export OG_START_TIMEOUT="${OG_START_TIMEOUT:-60}"
export PATH="/root/bin:${GAUSSHOME}/bin:${BINARYLIBS_ROOT}/buildtools/gcc10.3/gcc/bin:${PATH:-/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin}"
export LD_LIBRARY_PATH="${GAUSSHOME}/lib:${BINARYLIBS_ROOT}/buildtools/gcc10.3/gcc/lib64:${BINARYLIBS_ROOT}/buildtools/gcc10.3/isl/lib:${BINARYLIBS_ROOT}/buildtools/gcc10.3/mpc/lib:${BINARYLIBS_ROOT}/buildtools/gcc10.3/mpfr/lib:${BINARYLIBS_ROOT}/buildtools/gcc10.3/gmp/lib:${LD_LIBRARY_PATH:-}"

db_env() {
  cat <<EOF
export LANG='${LANG}'
export LC_ALL='${LC_ALL}'
export GAUSSHOME='${GAUSSHOME}'
export BINARYLIBS_ROOT='${BINARYLIBS_ROOT}'
export OG_DATA_DIR='${OG_DATA_DIR}'
export OG_LOG_DIR='${OG_LOG_DIR}'
export OG_PORT='${OG_PORT}'
export OG_NODENAME='${OG_NODENAME}'
export PATH='${PATH}'
export LD_LIBRARY_PATH='${LD_LIBRARY_PATH}'
EOF
}

run_db() {
  local command script
  command="$1"
  script="$(db_env)"
  runuser -u "${OG_RUN_USER}" -- env OG_PASSWORD="${OG_PASSWORD:-}" bash -lc "set -Eeuo pipefail
${script}
${command}"
}

cluster_initialized() {
  [[ -s "${OG_DATA_DIR}/PG_VERSION" ]]
}

configure_cluster() {
  local conf hba
  conf="${OG_DATA_DIR}/postgresql.conf"
  hba="${OG_DATA_DIR}/pg_hba.conf"

  sed -ri "s|^#?port = .*|port = ${OG_PORT}|" "${conf}"

  if grep -Eq "^#?listen_addresses =" "${conf}"; then
    sed -ri "s|^#?listen_addresses = .*|listen_addresses = '*'|" "${conf}"
  else
    printf "listen_addresses = '*'\n" >>"${conf}"
  fi

  if ! grep -Fqx "host all all 0.0.0.0/0 sha256" "${hba}"; then
    printf "host all all 0.0.0.0/0 sha256\n" >>"${hba}"
  fi

  if ! grep -Fqx "host all all ::/0 sha256" "${hba}"; then
    printf "host all all ::/0 sha256\n" >>"${hba}"
  fi
}

init_cluster() {
  if [[ -z "${OG_PASSWORD:-}" ]]; then
    echo "OG_PASSWORD is required on first boot" >&2
    exit 1
  fi

  mkdir -p "${OG_DATA_DIR}"
  find "${OG_DATA_DIR}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
  chown -R "${OG_RUN_USER}:${OG_RUN_USER}" "$(dirname "${OG_DATA_DIR}")" "${OG_DATA_DIR}"

  run_db 'gs_initdb -w "$OG_PASSWORD" -D "$OG_DATA_DIR" --nodename "$OG_NODENAME" --locale="$LANG"'
  configure_cluster
}

start_cluster() {
  mkdir -p "${OG_LOG_DIR}"
  chown -R "${OG_RUN_USER}:${OG_RUN_USER}" "${OG_LOG_DIR}" "$(dirname "${OG_DATA_DIR}")"
  run_db 'gs_ctl start -D "$OG_DATA_DIR" -Z single_node -l "$OG_LOG_DIR/server.log" -w -t "$OG_START_TIMEOUT"'
}

stop_cluster() {
  if cluster_initialized; then
    run_db 'gs_ctl stop -D "$OG_DATA_DIR" -m fast' || true
  fi
}

status_cluster() {
  run_db 'gs_ctl status -D "$OG_DATA_DIR" >/dev/null'
}

monitor_cluster() {
  trap 'stop_cluster; exit 0' TERM INT

  while true; do
    if ! status_cluster; then
      echo "openGauss server stopped unexpectedly" >&2
      if [[ -f "${OG_LOG_DIR}/server.log" ]]; then
        tail -n 200 "${OG_LOG_DIR}/server.log" >&2 || true
      fi
      exit 1
    fi
    sleep 5
  done
}

main() {
  if [[ "${1:-server}" != "server" ]]; then
    exec "$@"
  fi

  mkdir -p "$(dirname "${OG_DATA_DIR}")" "${OG_LOG_DIR}"
  chown -R "${OG_RUN_USER}:${OG_RUN_USER}" "$(dirname "${OG_DATA_DIR}")" "${OG_LOG_DIR}"

  if ! cluster_initialized; then
    init_cluster
  fi

  configure_cluster
  start_cluster
  monitor_cluster
}

main "$@"
