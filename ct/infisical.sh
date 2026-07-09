#!/usr/bin/env bash
source <(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/build.func)
# Copyright (c) 2021-2026 community-scripts ORG
# Author: Slaviša Arežina (tremor021)
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://infisical.com/

APP="Infisical"
var_tags="${var_tags:-auth}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-2048}"
var_disk="${var_disk:-6}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-no}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources
  if [[ ! -d /etc/infisical ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  # Fetch the package BEFORE stopping the running service. If the APT repo advertises a
  # version whose .deb is unavailable (e.g. HTTP 403 AccessDenied: a published index entry
  # pointing at a missing S3 artifact), this fails here while Infisical is still UP, instead
  # of after the stop — which would otherwise leave the secrets vault offline.
  msg_info "Fetching latest package"
  $STD apt update
  $STD apt install -y --download-only infisical-core
  msg_ok "Package fetched"

  # From the stop onward the service is down. On ANY failure in this window (backup, install,
  # reconfigure), bring it back up before deferring to the framework error handler, so a
  # mid-update failure never leaves Infisical offline.
  trap 'infisical-ctl start >/dev/null 2>&1 || true; error_handler' ERR

  msg_info "Stopping service"
  $STD infisical-ctl stop
  msg_ok "Service stopped"

  msg_info "Creating backup"
  [[ -f /opt/infisical_backup.sql ]] && rm -f /opt/infisical_backup.sql
  DB_PASS=$(grep -Po '(?<=^Password:\s).*' ~/infisical.creds | head -n1)
  PGPASSWORD=$DB_PASS pg_dump -U infisical -h localhost -d infisical_db > /opt/infisical_backup.sql
  msg_ok "Created backup"

  msg_info "Updating Infisical"
  $STD apt install -y infisical-core
  $STD infisical-ctl reconfigure
  msg_ok "Updated Infisical"

  msg_info "Starting service"
  infisical-ctl start
  msg_ok "Started service"
  msg_ok "Updated successfully!"
  exit
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}:8080${CL}"
