#!/bin/zsh

set -u

SCRIPT_NAME="${0:t}"
SCRIPT_SOURCE_RAW="${(%):-%N}"
DISPLAY_NAME="${SCRIPT_NAME}"
case "${SCRIPT_NAME}" in
  one_click_ssh_mac.*) DISPLAY_NAME="one_click_ssh_mac.command" ;;
esac

LOCAL_SSH_PORT=22
# Self-hosting configuration:
# The built-in QuickSSH bridge is configured here.
PAIR_SERVICE_HOST="eekqabw.cn"
PAIR_SERVICE_USER="pair"
PAIR_SERVICE_SSH_PORT=22
PAIR_SERVICE_PASSWORD="gzygzy"
DEFAULT_BRIDGE_HOST="eekqabw.cn"
DEFAULT_BRIDGE_USER="pair"
DEFAULT_BRIDGE_SSH_PORT=22
DEFAULT_BRIDGE_PASSWORD="gzygzy"
PAIR_TOKEN_PEPPER="one-click-ssh-pair-v1"
PAIR_TTL_SECONDS=1800
PAIR_TUNNEL_BASE=33000
PAIR_WEB_BASE="https://eekqabw.cn/pairing"
PAIR_REMOTE_DIR="pairing-public"
INSTALL_ROOT="${HOME}/.quickssh"
SESSION_FILE="${HOME}/.quickssh/session.json"
SESSION_KEY_FILE="${HOME}/.quickssh/session_key"
INSTALL_HELPER_PATH="${INSTALL_ROOT}/one_click_ssh_mac.command"
INSTALL_LAUNCHER_NAME="quickssh"
INSTALL_QUICK_COMMAND_NAME="quick"
INSTALL_LAUNCHER_DIR=""
INSTALL_LAUNCHER_PATH=""
INSTALL_QUICK_COMMAND_PATH=""
INSTALL_PATH_NOTE=""

PAIR_WORKDIR=""
PAIR_PRIVATE_KEY_FILE=""
PAIR_PUBLIC_KEY_FILE=""
PAIR_RECORD_FILE=""
PAIR_TOKEN=""
PAIR_MONITOR_PID=""
SELECTED_BRIDGE_KIND=""
SELECTED_BRIDGE_HOST=""
SELECTED_BRIDGE_USER=""
SELECTED_BRIDGE_PORT=""
SELECTED_BRIDGE_PASSWORD=""

is_placeholder_value() {
  local value="${1:-}"
  [[ -z "$value" || "$value" == *"YOUR_"* || "$value" == *"CHANGE_ME"* ]]
}

pair_service_endpoint_configured() {
  if is_placeholder_value "${PAIR_SERVICE_HOST}"; then
    return 1
  fi
  if is_placeholder_value "${PAIR_SERVICE_USER}"; then
    return 1
  fi
  if [[ "${PAIR_WEB_BASE}" == *"YOUR_DOMAIN_HERE"* ]]; then
    return 1
  fi
  return 0
}

pair_service_password_configured() {
  ! is_placeholder_value "${PAIR_SERVICE_PASSWORD}"
}

pair_service_configured() {
  pair_service_endpoint_configured && pair_service_password_configured
}

ensure_pair_service_password() {
  local prompt="${1:-Pairing service password: }"

  if pair_service_password_configured; then
    return 0
  fi

  PAIR_SERVICE_PASSWORD="$(read_secret "$prompt")"
  if [[ -z "${PAIR_SERVICE_PASSWORD}" ]]; then
    echo "[ERROR] Pairing service password cannot be empty."
    return 1
  fi
  echo "[OK] Pairing service password received."
}

default_bridge_configured() {
  if is_placeholder_value "${DEFAULT_BRIDGE_HOST}"; then
    return 1
  fi
  if is_placeholder_value "${DEFAULT_BRIDGE_USER}"; then
    return 1
  fi
  return 0
}

default_bridge_password_configured() {
  ! is_placeholder_value "${DEFAULT_BRIDGE_PASSWORD}"
}

print_selfhost_config_hint() {
  echo "[ERROR] QuickSSH server configuration is incomplete."
  echo "Edit the configuration block at the top of one_click_ssh_mac.command first."
  echo "Then redeploy the download files."
}

resolve_path() {
  local input_path="$1"
  if [[ -z "$input_path" ]]; then
    return 1
  fi
  if [[ "$input_path" == /* ]]; then
    printf "%s" "$input_path"
    return 0
  fi
  printf "%s/%s" "$(cd "$(dirname "$input_path")" && pwd)" "$(basename "$input_path")"
}

pick_launcher_dir() {
  local candidate=""

  for candidate in /opt/homebrew/bin /usr/local/bin "${HOME}/.local/bin" "${HOME}/bin"; do
    if [[ -d "$candidate" && -w "$candidate" ]]; then
      printf "%s" "$candidate"
      return 0
    fi
  done

  mkdir -p "${HOME}/.local/bin"
  if [[ -d "${HOME}/.local/bin" && -w "${HOME}/.local/bin" ]]; then
    printf "%s" "${HOME}/.local/bin"
    return 0
  fi

  mkdir -p "${INSTALL_ROOT}/bin"
  printf "%s" "${INSTALL_ROOT}/bin"
}

ensure_path_export() {
  local dir="$1"
  local line="export PATH=\"${dir}:\$PATH\""
  local rc=""

  case ":${PATH}:" in
    *":${dir}:"*) return 0 ;;
  esac

  for rc in "${HOME}/.zprofile" "${HOME}/.zshrc" "${HOME}/.bash_profile" "${HOME}/.bashrc"; do
    touch "$rc"
    if ! grep -qxF "$line" "$rc" 2>/dev/null; then
      printf "\n# quickssh\n%s\n" "$line" >> "$rc"
    fi
  done

  INSTALL_PATH_NOTE="Open a new Terminal window, or run: export PATH=\"${dir}:\$PATH\""
}

write_launcher_script() {
  local launcher_path="$1"
  cat > "$launcher_path" <<EOF
#!/bin/zsh
exec "${INSTALL_HELPER_PATH}" "\$@"
EOF
  chmod 755 "$launcher_path"
}

write_quick_command_script() {
  local launcher_path="$1"
  cat > "$launcher_path" <<EOF
#!/bin/zsh
if [[ "\${1:-}" == "ssh" ]]; then
  shift
  exec "${INSTALL_HELPER_PATH}" "\$@"
fi

echo "Usage:"
echo "  quick ssh"
echo "  quick ssh local"
echo "  quick ssh remote"
echo "  quick ssh receive"
echo "  quick ssh receive remote"
echo "  quick ssh send <local_path> [remote_path]"
echo "  quick ssh info"
exit 64
EOF
  chmod 755 "$launcher_path"
}

ensure_local_install() {
  local source_path=""
  local launcher_dir=""
  local launcher_path=""
  local quick_command_path=""
  local updated_install=0

  source_path="$(resolve_path "${SCRIPT_SOURCE_RAW:-$0}")" || return 0
  launcher_dir="$(pick_launcher_dir)"
  launcher_path="${launcher_dir}/${INSTALL_LAUNCHER_NAME}"
  quick_command_path="${launcher_dir}/${INSTALL_QUICK_COMMAND_NAME}"
  INSTALL_LAUNCHER_DIR="${launcher_dir}"
  INSTALL_LAUNCHER_PATH="${launcher_path}"
  INSTALL_QUICK_COMMAND_PATH="${quick_command_path}"

  mkdir -p "${INSTALL_ROOT}"

  if [[ ! -f "${INSTALL_HELPER_PATH}" ]] || ! cmp -s "${source_path}" "${INSTALL_HELPER_PATH}" 2>/dev/null; then
    cp "${source_path}" "${INSTALL_HELPER_PATH}" || return 1
    chmod 755 "${INSTALL_HELPER_PATH}" || return 1
    updated_install=1
  fi

  if [[ ! -f "${launcher_path}" ]] || ! grep -q "${INSTALL_HELPER_PATH}" "${launcher_path}" 2>/dev/null; then
    write_launcher_script "${launcher_path}" || return 1
    updated_install=1
  else
    chmod 755 "${launcher_path}" >/dev/null 2>&1 || true
  fi

  if [[ ! -e "${quick_command_path}" ]] || grep -q "${INSTALL_HELPER_PATH}" "${quick_command_path}" 2>/dev/null; then
    if [[ ! -f "${quick_command_path}" ]] || ! grep -q "${INSTALL_HELPER_PATH}" "${quick_command_path}" 2>/dev/null; then
      write_quick_command_script "${quick_command_path}" || return 1
      updated_install=1
    else
      chmod 755 "${quick_command_path}" >/dev/null 2>&1 || true
    fi
  else
    INSTALL_PATH_NOTE="The command '${quick_command_path}' already exists and was left unchanged. Use 'quickssh' or add your own 'quick ssh' alias."
  fi

  ensure_path_export "${launcher_dir}"

  if [[ "${source_path}" != "${INSTALL_HELPER_PATH}" && ${updated_install} -eq 1 ]]; then
    echo "[OK] quickssh has been installed locally."
    echo "Command    : ${launcher_path}"
    if [[ -f "${quick_command_path}" ]] && grep -q "${INSTALL_HELPER_PATH}" "${quick_command_path}" 2>/dev/null; then
      echo "Quick cmd  : quick ssh"
    fi
    echo "Local copy : ${INSTALL_HELPER_PATH}"
    if [[ -n "${INSTALL_PATH_NOTE}" ]]; then
      echo "${INSTALL_PATH_NOTE}"
    else
      echo "Next time just run: quick ssh"
    fi
    echo
  fi
}

pause_and_exit() {
  local code="${1:-0}"
  echo
  read -r "?Press Enter to close..."
  exit "$code"
}

print_header() {
  local label="$1"
  echo
  echo "=============================="
  echo "  ${label}"
  echo "=============================="
  echo
}

open_settings_app() {
  open -b com.apple.systempreferences >/dev/null 2>&1 || \
  open "/System/Applications/System Settings.app" >/dev/null 2>&1 || true
}

guide_full_disk_access() {
  echo
  echo "[ACTION REQUIRED] macOS blocked command-line Remote Login setup."
  echo "Apple requires Full Disk Access for the terminal app running this command."
  echo
  echo "Do this once:"
  echo "  1. Open System Settings"
  echo "  2. Go to Privacy & Security > Full Disk Access"
  echo "  3. Enable Full Disk Access for Terminal / iTerm / Warp"
  echo "  4. Return here and press Enter to retry"
  echo
  echo "If the same message appears again after enabling it,"
  echo "quit Terminal/iTerm once, reopen it, and rerun the helper."
  echo
  echo "Alternative:"
  echo "  Turn on System Settings > General > Sharing > Remote Login manually,"
  echo "  then return here and press Enter."
  open_settings_app
}

usage() {
  echo
  echo "Usage:"
  echo "  quick ssh"
  echo "    Open the Quick SSH helper menu."
  echo
  echo "  ${DISPLAY_NAME} local"
  echo "    Enable local SSH, create a 4-digit pairing code, and wait for a local receiver."
  echo
  echo "  ${DISPLAY_NAME} remote"
  echo "    Use the built-in bridge or enter another bridge for remote pairing."
  echo
  echo "  ${DISPLAY_NAME} receive"
  echo "    Choose local or remote receive mode, enter the 4-digit pairing code, and connect automatically."
  echo
  echo "  ${DISPLAY_NAME} receive remote"
  echo "    Enter a 4-digit remote pairing code and connect through the configured bridge."
  echo
  echo "  ${DISPLAY_NAME} send <local_path> [remote_path]"
  echo "    Transfer a file or directory to the paired device."
  echo "    Requires an active pairing session (local/remote + receive)."
  echo
  echo "  ${DISPLAY_NAME} info"
  echo "    Show current SSH status plus the pairing service and default bridge configuration."
  pause_and_exit 0
}

show_menu() {
  print_header "One-Click SSH Helper"
  echo "1. Local mode   - enable local SSH and wait with a 4-digit pairing code"
  echo "2. Remote SSH   - start remote pairing through a bridge server"
  echo "3. Info mode    - show current SSH client/server status"
  echo "4. Receive mode - choose local or remote, then enter a 4-digit pairing code"
  echo "5. Send mode    - send text or file to a paired device"
  echo
  read -r "?Select a mode [1-5]: " choice

  case "$choice" in
    1) local_mode ;;
    2) remote_mode ;;
    3) info_mode ;;
    4) receive_mode ;;
    5) send_mode ;;
    *) usage ;;
  esac
}

ensure_ssh_client() {
  if ! command -v ssh >/dev/null 2>&1; then
    echo "[ERROR] ssh was not found."
    echo "Install Xcode Command Line Tools or enable OpenSSH, then try again."
    return 1
  fi
}

ensure_pairing_tools() {
  ensure_ssh_client || return 1

  if ! command -v expect >/dev/null 2>&1; then
    echo "[ERROR] expect was not found."
    echo "This helper uses the macOS built-in expect command for password automation."
    return 1
  fi

  if ! command -v python3 >/dev/null 2>&1; then
    echo "[ERROR] python3 was not found."
    echo "python3 is required on this Mac to parse pairing records."
    return 1
  fi
}

is_local_server_ready() {
  nc -z 127.0.0.1 "${LOCAL_SSH_PORT}" >/dev/null 2>&1 && return 0
  nc -z ::1 "${LOCAL_SSH_PORT}" >/dev/null 2>&1 && return 0
  netstat -an 2>/dev/null | egrep -q "(^tcp|^tcp4|^tcp6).*[.]${LOCAL_SSH_PORT}[[:space:]].*LISTEN" && return 0
  return 1
}

enable_remote_login() {
  local output=""
  local exit_code=0

  while true; do
    output="$(sudo /usr/sbin/systemsetup -setremotelogin on 2>&1)"
    exit_code=$?

    if [[ $exit_code -eq 0 ]]; then
      [[ -n "$output" ]] && echo "$output"
      sudo launchctl kickstart -k system/com.openssh.sshd >/dev/null 2>&1 || true
      return 0
    fi

    [[ -n "$output" ]] && echo "$output"

    if [[ "$output" == *"Full Disk Access"* ]]; then
      guide_full_disk_access
      read -r "?Press Enter after completing the setting..."
      if is_local_server_ready; then
        return 0
      fi
      continue
    fi

    return 1
  done
}

prepare_local_ssh() {
  ensure_ssh_client || return 1

  if is_local_server_ready; then
    echo "[OK] Local SSH server is already listening on TCP ${LOCAL_SSH_PORT}."
    return 0
  fi

  if ! command -v /usr/sbin/systemsetup >/dev/null 2>&1; then
    echo "[ERROR] systemsetup was not found."
    echo "This Mac may not support toggling Remote Login from the command line."
    return 1
  fi

  echo "Preparing local SSH on this Mac..."
  echo "You may be prompted for your macOS password."

  if ! enable_remote_login; then
    return 1
  fi

  sleep 1
  if is_local_server_ready; then
    echo "[OK] Local SSH server is now listening on TCP ${LOCAL_SSH_PORT}."
    return 0
  fi

  echo "[ERROR] Remote Login appears enabled, but sshd is still not listening on TCP ${LOCAL_SSH_PORT}."
  echo "Open System Settings > General > Sharing and confirm Remote Login is on."
  return 1
}

read_secret() {
  local prompt="$1"
  local value=""
  local had_tty=0

  [[ -t 0 ]] && had_tty=1

  printf "%s" "$prompt" >&2
  if [[ $had_tty -eq 1 ]]; then
    stty -echo
  fi
  IFS= read -r value
  if [[ $had_tty -eq 1 ]]; then
    stty echo
  fi
  printf "\n" >&2
  printf "%s" "$value"
}

read_value() {
  local prompt="$1"
  local value=""
  printf "%s" "$prompt" >&2
  IFS= read -r value
  printf "%s" "$value"
}

read_value_with_default() {
  local prompt="$1"
  local fallback="$2"
  local value=""
  value="$(read_value "$prompt")"
  if [[ -z "$value" ]]; then
    value="$fallback"
  fi
  printf "%s" "$value"
}

choose_remote_bridge() {
  local choice=""
  local bridge_host=""
  local bridge_user=""
  local bridge_port=""
  local bridge_password=""

  SELECTED_BRIDGE_KIND=""
  SELECTED_BRIDGE_HOST=""
  SELECTED_BRIDGE_USER=""
  SELECTED_BRIDGE_PORT=""
  SELECTED_BRIDGE_PASSWORD=""

  echo "1. Use built-in server (no bridge password prompt)"
  echo "2. Enter another bridge server"
  echo
  read -r "?Select bridge [1-2]: " choice

  case "$choice" in
    1)
      if ! default_bridge_configured; then
        print_selfhost_config_hint
        return 1
      fi
      if ! default_bridge_password_configured; then
        echo "[ERROR] Built-in bridge password is not configured."
        return 1
      fi
      echo "[OK] Built-in server selected."
      SELECTED_BRIDGE_KIND="default"
      SELECTED_BRIDGE_HOST="${DEFAULT_BRIDGE_HOST}"
      SELECTED_BRIDGE_USER="${DEFAULT_BRIDGE_USER}"
      SELECTED_BRIDGE_PORT="${DEFAULT_BRIDGE_SSH_PORT}"
      SELECTED_BRIDGE_PASSWORD="${DEFAULT_BRIDGE_PASSWORD}"
      ;;
    2)
      bridge_host="$(read_value "Bridge host: ")"
      bridge_user="$(read_value "Bridge user: ")"
      bridge_port="$(read_value_with_default "Bridge SSH port [22]: " "22")"
      bridge_password="$(read_secret "Bridge password: ")"

      if [[ -z "$bridge_host" || -z "$bridge_user" ]]; then
        echo "[ERROR] Bridge host and user are required."
        return 1
      fi
      if [[ ! "$bridge_port" =~ ^[0-9]+$ ]]; then
        echo "[ERROR] Bridge SSH port must be a number."
        return 1
      fi
      if [[ -z "$bridge_password" ]]; then
        echo "[ERROR] Bridge password cannot be empty."
        return 1
      fi
      echo "[OK] Bridge password received."

      SELECTED_BRIDGE_KIND="custom"
      SELECTED_BRIDGE_HOST="${bridge_host}"
      SELECTED_BRIDGE_USER="${bridge_user}"
      SELECTED_BRIDGE_PORT="${bridge_port}"
      SELECTED_BRIDGE_PASSWORD="${bridge_password}"
      ;;
    *)
      echo "[ERROR] Invalid bridge selection."
      return 1
      ;;
  esac
}

run_ssh_with_expect() {
  local bridge_password="${1:-}"
  local target_password="${2:-}"
  shift 2

  EXPECT_QUIET_MODE="${EXPECT_QUIET_MODE:-0}" BRIDGE_PASSWORD="$bridge_password" TARGET_PASSWORD="$target_password" /usr/bin/expect -f /dev/stdin -- "$@" <<'EOF'
set timeout -1
set bridge_pw ""
set target_pw ""
if {[info exists env(BRIDGE_PASSWORD)]} {
  set bridge_pw $env(BRIDGE_PASSWORD)
}
if {[info exists env(TARGET_PASSWORD)]} {
  set target_pw $env(TARGET_PASSWORD)
}
if {[info exists env(EXPECT_QUIET_MODE)] && $env(EXPECT_QUIET_MODE) eq "1"} {
  log_user 0
}
set prompt_count 0
set bridge_pw_used 0
set target_pw_used 0

proc exit_with_child_status {} {
  catch wait result
  if {[llength $result] >= 4} {
    exit [lindex $result 3]
  }
  exit 1
}

spawn -noecho {*}$argv
expect {
  -re "(?i)are you sure you want to continue connecting.*" {
    send -- "yes\r"
    exp_continue
  }
  -re "(?i)(password|passphrase).*:" {
    incr prompt_count
    if {!$bridge_pw_used && $bridge_pw ne ""} {
      set bridge_pw_used 1
      send -- "$bridge_pw\r"
      exp_continue
    }
    if {!$target_pw_used && $target_pw ne ""} {
      set target_pw_used 1
      send -- "$target_pw\r"
      exp_continue
    }
    send_user "\nAUTH ERROR: Authentication failed or an unexpected extra password prompt appeared.\n"
    exit 255
  }
  eof {
    exit_with_child_status
  }
}
EOF
}

validate_bridge_access() {
  local bridge_host="$1"
  local bridge_user="$2"
  local bridge_port="$3"
  local bridge_password="$4"

  EXPECT_QUIET_MODE=1 run_ssh_with_expect "$bridge_password" "" \
    ssh -o StrictHostKeyChecking=accept-new \
    -o PreferredAuthentications=password,keyboard-interactive \
    -o PubkeyAuthentication=no \
    -p "${bridge_port}" "${bridge_user}@${bridge_host}" "exit 0"
}

pair_token_for_code() {
  printf "%s" "${PAIR_TOKEN_PEPPER}:${1}" | shasum -a 256 | awk '{print substr($1,1,24)}'
}

pair_port_for_code() {
  printf "%s" "$((PAIR_TUNNEL_BASE + 10#$1))"
}

pair_expiry_iso() {
  python3 - <<PY
from datetime import datetime, timedelta, timezone
print((datetime.now(timezone.utc) + timedelta(seconds=${PAIR_TTL_SECONDS})).strftime("%Y-%m-%dT%H:%M:%SZ"))
PY
}

now_iso() {
  python3 - <<'PY'
from datetime import datetime, timezone
print(datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
PY
}

primary_ipv4() {
  local iface=""
  local ip=""

  iface="$(route -n get default 2>/dev/null | awk '/interface:/{print $2; exit}')"
  if [[ -n "$iface" ]]; then
    ip="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
  fi

  if [[ -z "$ip" ]]; then
    ip="$(ifconfig | awk '/inet / && $2 != "127.0.0.1" && $2 !~ /^169\.254\./ { print $2; exit }')"
  fi

  printf "%s" "$ip"
}

pair_lookup_url() {
  printf "%s/%s.json" "$PAIR_WEB_BASE" "$1"
}

choose_pair_code() {
  local code=""
  local token=""
  local url=""
  local attempts=0

  while [[ $attempts -lt 40 ]]; do
    code="$(printf '%04d' $(( (RANDOM % 9000) + 1000 )))"
    token="$(pair_token_for_code "$code")"
    url="$(pair_lookup_url "$token")"
    if ! curl -fsS -o /dev/null "$url" 2>/dev/null; then
      printf "%s" "$code"
      return 0
    fi
    attempts=$((attempts + 1))
  done

  return 1
}

create_pair_workspace() {
  local tmp_root="${TMPDIR:-/tmp}"
  tmp_root="${tmp_root%/}"
  PAIR_WORKDIR="$(mktemp -d "${tmp_root}/one_click_pair.XXXXXX")"
  mkdir -p "${PAIR_WORKDIR}"
}

cleanup_pairing() {
  local token="${PAIR_TOKEN:-}"

  [[ -n "${PAIR_MONITOR_PID:-}" ]] && kill "${PAIR_MONITOR_PID}" >/dev/null 2>&1 || true

  if [[ -n "${PAIR_PUBLIC_KEY_FILE:-}" && -f "${PAIR_PUBLIC_KEY_FILE}" ]]; then
    remove_authorized_key "${PAIR_PUBLIC_KEY_FILE}" >/dev/null 2>&1 || true
  fi

  if [[ -n "$token" ]]; then
    delete_pair_record "${token}" >/dev/null 2>&1 || true
  fi

  clear_session
  [[ -n "${PAIR_WORKDIR:-}" && -d "${PAIR_WORKDIR}" ]] && rm -rf "${PAIR_WORKDIR}" >/dev/null 2>&1 || true
}

install_cleanup_trap() {
  trap 'cleanup_pairing; exit 0' INT TERM HUP
}

generate_pair_keypair() {
  local code="$1"
  PAIR_PRIVATE_KEY_FILE="${PAIR_WORKDIR}/pair_key"
  ssh-keygen -q -t ed25519 -N "" -C "one-click-pair-${code}" -f "${PAIR_PRIVATE_KEY_FILE}" >/dev/null
  PAIR_PUBLIC_KEY_FILE="${PAIR_PRIVATE_KEY_FILE}.pub"
}

install_authorized_key() {
  local pubfile="$1"
  local line=""
  line="$(cat "$pubfile")"

  mkdir -p "${HOME}/.ssh"
  chmod 700 "${HOME}/.ssh"
  touch "${HOME}/.ssh/authorized_keys"
  chmod 600 "${HOME}/.ssh/authorized_keys"

  if ! grep -qxF "$line" "${HOME}/.ssh/authorized_keys" 2>/dev/null; then
    printf "%s\n" "$line" >> "${HOME}/.ssh/authorized_keys"
  fi
}

remove_authorized_key() {
  local pubfile="$1"
  local line=""
  local tmpfile=""

  [[ ! -f "$pubfile" || ! -f "${HOME}/.ssh/authorized_keys" ]] && return 0
  line="$(cat "$pubfile")"
  tmpfile="${PAIR_WORKDIR}/authorized_keys.tmp"
  grep -vxF "$line" "${HOME}/.ssh/authorized_keys" > "$tmpfile" 2>/dev/null || true
  cat "$tmpfile" > "${HOME}/.ssh/authorized_keys"
  chmod 600 "${HOME}/.ssh/authorized_keys"
}

write_pair_record() {
  local mode="$1"
  local code="$2"
  local token="$3"
  local target_user="$4"
  local local_host="$5"
  local local_port="$6"
  local tunnel_port="$7"
  local keyfile="$8"
  local output_file="$9"
  local bridge_kind="${10}"
  local bridge_host="${11}"
  local bridge_user="${12}"
  local bridge_port="${13}"

  PAIR_MODE="$mode" \
  PAIR_CODE="$code" \
  PAIR_TOKEN_VAL="$token" \
  PAIR_TARGET_USER="$target_user" \
  PAIR_LOCAL_HOST="$local_host" \
  PAIR_LOCAL_PORT="$local_port" \
  PAIR_TUNNEL_PORT="$tunnel_port" \
  PAIR_BRIDGE_KIND="$bridge_kind" \
  PAIR_BRIDGE_HOST="$bridge_host" \
  PAIR_BRIDGE_USER="$bridge_user" \
  PAIR_BRIDGE_PORT="$bridge_port" \
  PAIR_CREATED_AT="$(now_iso)" \
  PAIR_EXPIRES_AT="$(pair_expiry_iso)" \
  PAIR_PRIVATE_KEY_B64="$(base64 < "$keyfile" | tr -d '\n')" \
  python3 - <<'PY' > "$output_file"
import json, os
record = {
    "mode": os.environ["PAIR_MODE"],
    "code": os.environ["PAIR_CODE"],
    "token": os.environ["PAIR_TOKEN_VAL"],
    "target_user": os.environ["PAIR_TARGET_USER"],
    "local_host": os.environ["PAIR_LOCAL_HOST"],
    "local_port": int(os.environ["PAIR_LOCAL_PORT"]),
    "tunnel_port": int(os.environ["PAIR_TUNNEL_PORT"]),
    "bridge_kind": os.environ["PAIR_BRIDGE_KIND"],
    "bridge_host": os.environ["PAIR_BRIDGE_HOST"],
    "bridge_user": os.environ["PAIR_BRIDGE_USER"],
    "bridge_port": int(os.environ["PAIR_BRIDGE_PORT"]),
    "private_key_b64": os.environ["PAIR_PRIVATE_KEY_B64"],
    "created_at": os.environ["PAIR_CREATED_AT"],
    "expires_at": os.environ["PAIR_EXPIRES_AT"],
    "claimed_at": "",
    "claimed_mode": "",
}
print(json.dumps(record, separators=(",", ":")))
PY
}

upload_pair_record() {
  local record_file="$1"
  local token="$2"
  EXPECT_QUIET_MODE=1 run_ssh_with_expect "${PAIR_SERVICE_PASSWORD}" "" scp -P "${PAIR_SERVICE_SSH_PORT}" -o StrictHostKeyChecking=accept-new "$record_file" "${PAIR_SERVICE_USER}@${PAIR_SERVICE_HOST}:${PAIR_REMOTE_DIR}/${token}.json" || return 1
  EXPECT_QUIET_MODE=1 run_ssh_with_expect "${PAIR_SERVICE_PASSWORD}" "" ssh -o StrictHostKeyChecking=accept-new -p "${PAIR_SERVICE_SSH_PORT}" "${PAIR_SERVICE_USER}@${PAIR_SERVICE_HOST}" "chmod 644 ${PAIR_REMOTE_DIR}/${token}.json"
}

delete_pair_record() {
  local token="$1"
  EXPECT_QUIET_MODE=1 run_ssh_with_expect "${PAIR_SERVICE_PASSWORD}" "" ssh -o StrictHostKeyChecking=accept-new -p "${PAIR_SERVICE_SSH_PORT}" "${PAIR_SERVICE_USER}@${PAIR_SERVICE_HOST}" "rm -f ${PAIR_REMOTE_DIR}/${token}.json"
}

fetch_pair_record() {
  local token="$1"
  local output_file="$2"
  curl -fsSL "$(pair_lookup_url "$token")" -o "$output_file"
}

pair_field() {
  local file="$1"
  local field="$2"
  python3 - <<PY
import json
with open("$file", "r", encoding="utf-8") as f:
    data = json.load(f)
value = data.get("$field", "")
if isinstance(value, bool):
    print("true" if value else "false")
elif value is None:
    print("")
else:
    print(value)
PY
}

pair_update_claim() {
  local file="$1"
  local mode="$2"
  local recv_user="${3:-}"
  local recv_host="${4:-}"
  local recv_port="${5:-0}"
  local recv_tunnel="${6:-0}"
  PAIR_CLAIM_MODE="$mode" \
  PAIR_CLAIM_AT="$(now_iso)" \
  PAIR_RECV_USER="$recv_user" \
  PAIR_RECV_HOST="$recv_host" \
  PAIR_RECV_PORT="$recv_port" \
  PAIR_RECV_TUNNEL="$recv_tunnel" \
  python3 - <<'PY' "$file"
import json, os, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)
data["claimed_at"] = os.environ["PAIR_CLAIM_AT"]
data["claimed_mode"] = os.environ["PAIR_CLAIM_MODE"]
data["receiver_user"] = os.environ["PAIR_RECV_USER"]
data["receiver_host"] = os.environ["PAIR_RECV_HOST"]
data["receiver_port"] = int(os.environ["PAIR_RECV_PORT"])
data["receiver_tunnel_port"] = int(os.environ["PAIR_RECV_TUNNEL"])
with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, separators=(",", ":"))
PY
}

write_private_key_from_record() {
  local record_file="$1"
  local key_path="$2"
  python3 - <<PY
import base64, json
with open("$record_file", "r", encoding="utf-8") as f:
    data = json.load(f)
with open("$key_path", "wb") as f:
    f.write(base64.b64decode(data["private_key_b64"]))
PY
  chmod 600 "$key_path"
}

pair_reverse_port_for_code() {
  printf "%s" "$((PAIR_TUNNEL_BASE + 10000 + 10#$1))"
}

save_session() {
  local role="$1"
  local mode="$2"
  local target_user="$3"
  local target_host="$4"
  local target_port="$5"
  local tunnel_port="$6"
  local bridge_kind="$7"
  local bridge_host="$8"
  local bridge_user="$9"
  local bridge_port="${10}"

  mkdir -p "${INSTALL_ROOT}"
  SESSION_ROLE="$role" \
  SESSION_MODE="$mode" \
  SESSION_TARGET_USER="$target_user" \
  SESSION_TARGET_HOST="$target_host" \
  SESSION_TARGET_PORT="$target_port" \
  SESSION_TUNNEL_PORT="$tunnel_port" \
  SESSION_BRIDGE_KIND="$bridge_kind" \
  SESSION_BRIDGE_HOST="$bridge_host" \
  SESSION_BRIDGE_USER="$bridge_user" \
  SESSION_BRIDGE_PORT="$bridge_port" \
  SESSION_KEY="$SESSION_KEY_FILE" \
  python3 - <<'PY' > "$SESSION_FILE"
import json, os
record = {
    "role": os.environ["SESSION_ROLE"],
    "mode": os.environ["SESSION_MODE"],
    "target_user": os.environ["SESSION_TARGET_USER"],
    "target_host": os.environ["SESSION_TARGET_HOST"],
    "target_port": int(os.environ["SESSION_TARGET_PORT"]),
    "tunnel_port": int(os.environ["SESSION_TUNNEL_PORT"]),
    "bridge_kind": os.environ["SESSION_BRIDGE_KIND"],
    "bridge_host": os.environ["SESSION_BRIDGE_HOST"],
    "bridge_user": os.environ["SESSION_BRIDGE_USER"],
    "bridge_port": int(os.environ["SESSION_BRIDGE_PORT"]),
    "key_path": os.environ["SESSION_KEY"],
}
print(json.dumps(record, indent=2))
PY
}

load_session() {
  if [[ ! -f "$SESSION_FILE" ]]; then
    return 1
  fi
  python3 - <<'PY' "$SESSION_FILE"
import json, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)
for key, val in data.items():
    print(f"{key}={val}")
PY
}

session_field() {
  local field="$1"
  if [[ ! -f "$SESSION_FILE" ]]; then
    return 1
  fi
  python3 - <<PY "$SESSION_FILE"
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
val = data.get("$field", "")
print("" if val is None else str(val))
PY
}

clear_session() {
  rm -f "$SESSION_FILE" "$SESSION_KEY_FILE" >/dev/null 2>&1 || true
}

persist_session_key() {
  local src_key="$1"
  mkdir -p "${INSTALL_ROOT}"
  cp "$src_key" "$SESSION_KEY_FILE"
  chmod 600 "$SESSION_KEY_FILE"
}

monitor_pair_claim() {
  local token="$1"
  local host_mode="$2"
  local reported=""
  local claim_file="${PAIR_WORKDIR}/claim.json"

  while true; do
    if curl -fsSL "$(pair_lookup_url "$token")" -o "$claim_file" 2>/dev/null; then
      local claimed_at=""
      local claimed_mode=""
      claimed_at="$(pair_field "$claim_file" "claimed_at")"
      claimed_mode="$(pair_field "$claim_file" "claimed_mode")"
      if [[ -n "$claimed_at" && "$claimed_at" != "$reported" ]]; then
        echo
        echo "[PAIRING] Receiver checked in via ${claimed_mode} mode at ${claimed_at}."
        echo "You can now use: quickssh send <local_path> <remote_path>"
        reported="$claimed_at"
        local recv_user="" recv_host="" recv_port="" recv_tunnel=""
        recv_user="$(pair_field "$claim_file" "receiver_user")"
        recv_host="$(pair_field "$claim_file" "receiver_host")"
        recv_port="$(pair_field "$claim_file" "receiver_port")"
        recv_tunnel="$(pair_field "$claim_file" "receiver_tunnel_port")"
        if [[ -n "$recv_host" ]]; then
          local bridge_kind="" bridge_host="" bridge_user="" bridge_port=""
          bridge_kind="$(pair_field "$claim_file" "bridge_kind")"
          bridge_host="$(pair_field "$claim_file" "bridge_host")"
          bridge_user="$(pair_field "$claim_file" "bridge_user")"
          bridge_port="$(pair_field "$claim_file" "bridge_port")"
          local tgt_host="$recv_host" tgt_port="$recv_port" tgt_tunnel="0"
          if [[ "$host_mode" == "remote" ]]; then
            tgt_host="127.0.0.1"
            tgt_tunnel="${recv_tunnel}"
            tgt_port="${recv_tunnel}"
          fi
          save_session "host" "$host_mode" "$recv_user" "$tgt_host" "$tgt_port" "$tgt_tunnel" "$bridge_kind" "$bridge_host" "$bridge_user" "$bridge_port"
          echo "[OK] Session updated — receiver: ${recv_user}@${recv_host}"
        fi
      fi
    fi
    sleep 3
  done
}

start_pair_monitor() {
  monitor_pair_claim "$1" "$2" &
  PAIR_MONITOR_PID=$!
}

print_pair_banner() {
  local label="$1"
  local code="$2"

  echo
  echo "===== ${label} ====="
  echo "Pair code : ${code}"
  if [[ "$label" == *"REMOTE"* ]]; then
    echo "Receiver  : choose menu 4, pick remote, or run 'quick ssh receive remote' and enter ${code}"
  else
    echo "Receiver  : choose menu 4, pick local, or run 'quick ssh receive local' and enter ${code}"
  fi
  echo
}

local_mode() {
  local pair_code=""
  local token=""
  local local_ip=""

  print_header "Local Mode"
  ensure_pairing_tools || pause_and_exit 1
  if ! pair_service_endpoint_configured; then
    print_selfhost_config_hint
    pause_and_exit 1
  fi
  ensure_pair_service_password "Pairing service password: " || pause_and_exit 1

  if ! prepare_local_ssh; then
    echo
    echo "[ERROR] Failed to prepare local SSH."
    pause_and_exit 1
  fi

  local_ip="$(primary_ipv4)"
  if [[ -z "$local_ip" ]]; then
    echo "[ERROR] No usable local IPv4 address was found."
    pause_and_exit 1
  fi

  create_pair_workspace

  pair_code="$(choose_pair_code)"
  if [[ -z "$pair_code" ]]; then
    cleanup_pairing
    echo "[ERROR] Failed to allocate a 4-digit pair code."
    pause_and_exit 1
  fi

  token="$(pair_token_for_code "$pair_code")"
  PAIR_TOKEN="$token"
  generate_pair_keypair "$pair_code"
  install_authorized_key "${PAIR_PUBLIC_KEY_FILE}"
  persist_session_key "${PAIR_PRIVATE_KEY_FILE}"
  PAIR_RECORD_FILE="${PAIR_WORKDIR}/pair.json"
  write_pair_record "local" "$pair_code" "$token" "$USER" "$local_ip" "$LOCAL_SSH_PORT" "0" "${PAIR_PRIVATE_KEY_FILE}" "${PAIR_RECORD_FILE}" "none" "" "" "0"

  if ! upload_pair_record "${PAIR_RECORD_FILE}" "$token"; then
    cleanup_pairing
    echo "[ERROR] Failed to publish the local pairing record."
    pause_and_exit 1
  fi

  install_cleanup_trap
  start_pair_monitor "$token" "local"

  echo "Local SSH is ready on ${local_ip}:${LOCAL_SSH_PORT}."
  print_pair_banner "LOCAL PAIRING" "$pair_code"
  echo "This Mac is waiting for a local receiver."
  echo "Keep this window open until the receiver has connected."

  while true; do
    sleep 60
  done
}

remote_mode() {
  local bridge_kind=""
  local bridge_host=""
  local bridge_user=""
  local bridge_port=""
  local bridge_password=""
  local pair_code=""
  local token=""
  local tunnel_port=""
  local ssh_exit=0

  print_header "Remote SSH"
  ensure_pairing_tools || pause_and_exit 1
  if ! pair_service_endpoint_configured; then
    print_selfhost_config_hint
    pause_and_exit 1
  fi

  if ! prepare_local_ssh; then
    echo
    echo "[ERROR] Failed to prepare local SSH."
    pause_and_exit 1
  fi

  echo "Choose which bridge to use for remote pairing:"
  choose_remote_bridge || pause_and_exit 1
  bridge_kind="${SELECTED_BRIDGE_KIND}"
  bridge_host="${SELECTED_BRIDGE_HOST}"
  bridge_user="${SELECTED_BRIDGE_USER}"
  bridge_port="${SELECTED_BRIDGE_PORT}"
  bridge_password="${SELECTED_BRIDGE_PASSWORD}"

  echo
  echo "Checking the selected bridge login..."
  if ! validate_bridge_access "${bridge_host}" "${bridge_user}" "${bridge_port}" "${bridge_password}"; then
    echo "[ERROR] The selected bridge login failed."
    echo "Please rerun remote mode and try again."
    pause_and_exit 1
  fi
  echo "[OK] Bridge login verified."
  if ! pair_service_password_configured; then
    if [[ "${bridge_kind}" == "default" && "${bridge_host}" == "${PAIR_SERVICE_HOST}" && "${bridge_user}" == "${PAIR_SERVICE_USER}" ]]; then
      PAIR_SERVICE_PASSWORD="${bridge_password}"
      echo "[OK] Pairing service will use the selected bridge credential."
    else
      ensure_pair_service_password "Pairing service password: " || pause_and_exit 1
    fi
  fi
  create_pair_workspace

  pair_code="$(choose_pair_code)"
  if [[ -z "$pair_code" ]]; then
    cleanup_pairing
    echo "[ERROR] Failed to allocate a 4-digit pair code."
    pause_and_exit 1
  fi

  token="$(pair_token_for_code "$pair_code")"
  tunnel_port="$(pair_port_for_code "$pair_code")"
  PAIR_TOKEN="$token"
  generate_pair_keypair "$pair_code"
  install_authorized_key "${PAIR_PUBLIC_KEY_FILE}"
  persist_session_key "${PAIR_PRIVATE_KEY_FILE}"
  PAIR_RECORD_FILE="${PAIR_WORKDIR}/pair.json"
  write_pair_record "remote" "$pair_code" "$token" "$USER" "" "$LOCAL_SSH_PORT" "$tunnel_port" "${PAIR_PRIVATE_KEY_FILE}" "${PAIR_RECORD_FILE}" "${bridge_kind}" "${bridge_host}" "${bridge_user}" "${bridge_port}"

  if ! upload_pair_record "${PAIR_RECORD_FILE}" "$token"; then
    cleanup_pairing
    echo "[ERROR] Failed to publish the remote pairing record."
    pause_and_exit 1
  fi

  install_cleanup_trap
  start_pair_monitor "$token" "remote"

  print_pair_banner "REMOTE PAIRING" "$pair_code"
  echo "Remote bridge : ${bridge_user}@${bridge_host}:${bridge_port}"
  echo "Tunnel port   : 127.0.0.1:${tunnel_port} on the bridge"
  echo "Keep this window open while waiting for the receiver."
  echo
  echo "Starting the bridge tunnel..."
  echo

  run_ssh_with_expect "$bridge_password" "" ssh -o StrictHostKeyChecking=accept-new -o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -N -T -R "127.0.0.1:${tunnel_port}:127.0.0.1:${LOCAL_SSH_PORT}" -p "${bridge_port}" "${bridge_user}@${bridge_host}"
  ssh_exit=$?
  cleanup_pairing

  echo
  echo "Remote mode ended with exit code ${ssh_exit}."
  if [[ ${ssh_exit} -ne 0 ]]; then
    echo "Check these items:"
    echo "  - The selected bridge account is valid"
    echo "  - The selected bridge is reachable"
    echo "  - The local SSH server is still listening on TCP ${LOCAL_SSH_PORT}"
  fi
  pause_and_exit "${ssh_exit}"
}

cleanup_receive() {
  local pubkey_file="${1:-}"
  local rev_tunnel_pid="${2:-}"

  if [[ -n "$pubkey_file" && -f "$pubkey_file" ]]; then
    remove_authorized_key "$pubkey_file" >/dev/null 2>&1 || true
  fi
  [[ -n "$rev_tunnel_pid" ]] && kill "$rev_tunnel_pid" >/dev/null 2>&1 || true
  clear_session
}

receive_mode() {
  local explicit_receive_mode="${1:-}"
  local receive_choice=""
  local receive_mode=""
  local pair_code=""
  local token=""
  local record_file=""
  local target_mode=""
  local target_user=""
  local local_host=""
  local local_port=""
  local tunnel_port=""
  local bridge_kind=""
  local bridge_host=""
  local bridge_user=""
  local bridge_port=""
  local bridge_password=""
  local key_path=""
  local ssh_exit=0
  local receiver_ip=""
  local receiver_reverse_tunnel_port="0"
  local receiver_pubkey_file=""
  local reverse_tunnel_pid=""

  print_header "Receive Mode"
  ensure_pairing_tools || pause_and_exit 1
  if ! pair_service_endpoint_configured; then
    print_selfhost_config_hint
    pause_and_exit 1
  fi

  case "$explicit_receive_mode" in
    "")
      echo "1. Receive from Local mode"
      echo "2. Receive from Remote mode"
      echo
      read -r "?Select receive type [1-2]: " receive_choice

      case "$receive_choice" in
        1) receive_mode="local" ;;
        2) receive_mode="remote" ;;
        *) usage ;;
      esac
      ;;
    local)
      receive_mode="local"
      ;;
    remote)
      receive_mode="remote"
      ;;
    *)
      usage
      ;;
  esac

  read -r "?4-digit pair code: " pair_code
  [[ ! "$pair_code" =~ ^[0-9]{4}$ ]] && echo "[ERROR] Pair code must be 4 digits." && pause_and_exit 1

  create_pair_workspace
  token="$(pair_token_for_code "$pair_code")"
  record_file="${PAIR_WORKDIR}/pair.json"

  if ! fetch_pair_record "$token" "$record_file"; then
    echo "[ERROR] Pair code ${pair_code} was not found or has expired."
    pause_and_exit 1
  fi

  target_mode="$(pair_field "$record_file" "mode")"
  target_user="$(pair_field "$record_file" "target_user")"
  local_host="$(pair_field "$record_file" "local_host")"
  local_port="$(pair_field "$record_file" "local_port")"
  tunnel_port="$(pair_field "$record_file" "tunnel_port")"
  bridge_kind="$(pair_field "$record_file" "bridge_kind")"
  bridge_host="$(pair_field "$record_file" "bridge_host")"
  bridge_user="$(pair_field "$record_file" "bridge_user")"
  bridge_port="$(pair_field "$record_file" "bridge_port")"

  if [[ "$target_mode" != "$receive_mode" ]]; then
    echo "[ERROR] Pair code ${pair_code} belongs to ${target_mode} mode, not ${receive_mode} mode."
    pause_and_exit 1
  fi

  key_path="${PAIR_WORKDIR}/receiver_key"
  write_private_key_from_record "$record_file" "$key_path"
  persist_session_key "$key_path"

  if ! prepare_local_ssh; then
    echo "[WARN] Could not enable SSH on this Mac. The host side will not be able to send files to you."
  else
    receiver_pubkey_file="${PAIR_WORKDIR}/reverse_pub.pub"
    ssh-keygen -y -f "$key_path" > "$receiver_pubkey_file" 2>/dev/null
    if [[ -f "$receiver_pubkey_file" && -s "$receiver_pubkey_file" ]]; then
      install_authorized_key "$receiver_pubkey_file"
    fi
  fi

  receiver_ip="$(primary_ipv4)"

  if [[ "$receive_mode" == "remote" ]]; then
    if [[ -z "$bridge_host" || -z "$bridge_user" || -z "$bridge_port" ]]; then
      echo "[ERROR] This remote pair record is missing bridge information."
      rm -rf "${PAIR_WORKDIR}" >/dev/null 2>&1 || true
      pause_and_exit 1
    fi

    if [[ "$bridge_kind" == "default" ]]; then
      if ! default_bridge_password_configured; then
        echo "[ERROR] Built-in bridge password is not configured."
        rm -rf "${PAIR_WORKDIR}" >/dev/null 2>&1 || true
        pause_and_exit 1
      fi
      bridge_password="${DEFAULT_BRIDGE_PASSWORD}"
      echo "[OK] Built-in server selected."
    else
      bridge_password="$(read_secret "Bridge password for ${bridge_user}@${bridge_host}: ")"
    fi

    if [[ -z "$bridge_password" ]]; then
      echo "[ERROR] Bridge password cannot be empty."
      rm -rf "${PAIR_WORKDIR}" >/dev/null 2>&1 || true
      pause_and_exit 1
    fi

    if [[ "$bridge_kind" != "default" ]]; then
      echo "[OK] Bridge password received."
    fi
    echo "Checking the bridge login..."
    if ! validate_bridge_access "${bridge_host}" "${bridge_user}" "${bridge_port}" "${bridge_password}"; then
      echo "[ERROR] The bridge login failed."
      rm -rf "${PAIR_WORKDIR}" >/dev/null 2>&1 || true
      pause_and_exit 1
    fi

    if is_local_server_ready; then
      receiver_reverse_tunnel_port="$(pair_reverse_port_for_code "$pair_code")"
      echo "Starting reverse tunnel for bidirectional send..."
      run_ssh_with_expect "$bridge_password" "" \
        ssh -o StrictHostKeyChecking=accept-new \
        -o PreferredAuthentications=password,keyboard-interactive \
        -o PubkeyAuthentication=no \
        -o ExitOnForwardFailure=yes \
        -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
        -f -N -T \
        -R "127.0.0.1:${receiver_reverse_tunnel_port}:127.0.0.1:${LOCAL_SSH_PORT}" \
        -p "${bridge_port}" "${bridge_user}@${bridge_host}"
      if [[ $? -eq 0 ]]; then
        reverse_tunnel_pid="$(ps -eo pid,command | grep "[s]sh.*-R.*${receiver_reverse_tunnel_port}" | awk '{print $1}' | head -1)"
        echo "[OK] Reverse tunnel on bridge port ${receiver_reverse_tunnel_port}."
      else
        echo "[WARN] Reverse tunnel failed. Host-to-receiver send will not work."
        receiver_reverse_tunnel_port="0"
      fi
    fi
  fi

  pair_update_claim "$record_file" "$receive_mode" "$USER" "${receiver_ip}" "${LOCAL_SSH_PORT}" "${receiver_reverse_tunnel_port}"
  upload_pair_record "$record_file" "$token" >/dev/null 2>&1 || true

  if [[ "$receive_mode" == "local" ]]; then
    save_session "receiver" "local" "$target_user" "$local_host" "$local_port" "0" "none" "" "" "0"
  else
    save_session "receiver" "remote" "$target_user" "127.0.0.1" "$tunnel_port" "$tunnel_port" "$bridge_kind" "$bridge_host" "$bridge_user" "$bridge_port"
  fi

  trap "cleanup_receive '${receiver_pubkey_file}' '${reverse_tunnel_pid}'; exit 0" INT TERM HUP

  echo
  echo "Pair code : ${pair_code}"
  echo "Target    : ${target_user}"
  echo "Mode      : ${receive_mode}"
  echo
  echo "Connecting automatically..."
  echo "Use 'quickssh send <local_path> <remote_path>' from another terminal to transfer files."
  echo

  if [[ "$receive_mode" == "local" ]]; then
    ssh -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -p "${local_port}" "${target_user}@${local_host}"
    ssh_exit=$?
  else
    run_ssh_with_expect "$bridge_password" "" \
      ssh -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
      -o "ProxyCommand=ssh -o StrictHostKeyChecking=accept-new -o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -W %h:%p -p ${bridge_port} ${bridge_user}@${bridge_host}" \
      -p "${tunnel_port}" "${target_user}@127.0.0.1"
    ssh_exit=$?
  fi

  echo
  echo "Receive mode ended with exit code ${ssh_exit}."
  if [[ ${ssh_exit} -ne 0 ]]; then
    echo "Check these items:"
    echo "  - The sender still has the pairing window open"
    echo "  - The 4-digit pair code was entered correctly"
    if [[ "$receive_mode" == "remote" ]]; then
      echo "  - The remote bridge account is still valid"
    fi
  fi
  cleanup_receive "$receiver_pubkey_file" "$reverse_tunnel_pid"
  rm -rf "${PAIR_WORKDIR}" >/dev/null 2>&1 || true
  pause_and_exit "${ssh_exit}"
}

send_mode() {
  local src_path="${1:-}"
  local dest_path="${2:-}"
  local role=""
  local mode=""
  local target_user=""
  local target_host=""
  local target_port=""
  local tunnel_port=""
  local bridge_kind=""
  local bridge_host=""
  local bridge_user=""
  local bridge_port=""
  local bridge_password=""
  local key_path=""
  local send_exit=0
  local abs_src=""
  local dest_dir=""
  local dest_name=""

  if [[ ! -f "$SESSION_FILE" ]]; then
    echo "[ERROR] No active session."
    echo "Start a pairing session first (local/remote + receive), then use send."
    pause_and_exit 1
  fi

  if [[ -z "$src_path" ]]; then
    echo "Usage: quickssh send <local_path> <remote_path>"
    echo "  local_path  : file or directory on this Mac"
    echo "  remote_path : destination path on the paired device"
    pause_and_exit 1
  fi

  if [[ ! -e "$src_path" ]]; then
    echo "[ERROR] Local path not found: ${src_path}"
    pause_and_exit 1
  fi

  abs_src="$(resolve_path "$src_path")"
  if [[ -z "$dest_path" ]]; then
    dest_path="Downloads/QuickSSH/$(basename "$abs_src")"
  fi

  role="$(session_field "role")"
  mode="$(session_field "mode")"
  target_user="$(session_field "target_user")"
  target_host="$(session_field "target_host")"
  target_port="$(session_field "target_port")"
  tunnel_port="$(session_field "tunnel_port")"
  bridge_kind="$(session_field "bridge_kind")"
  bridge_host="$(session_field "bridge_host")"
  bridge_user="$(session_field "bridge_user")"
  bridge_port="$(session_field "bridge_port")"
  key_path="$SESSION_KEY_FILE"

  if [[ ! -f "$key_path" ]]; then
    echo "[ERROR] Session key not found. The session may have expired."
    pause_and_exit 1
  fi

  if [[ -z "$target_user" || -z "$target_host" ]]; then
    if [[ "$role" == "host" ]]; then
      echo "[ERROR] Receiver has not connected yet. Wait for the receiver to join, then try again."
    else
      echo "[ERROR] Session has incomplete connection info."
    fi
    pause_and_exit 1
  fi

  dest_dir="$(dirname "$dest_path")"
  [[ "$dest_dir" == "." ]] && dest_dir=""

  if [[ "$mode" == "remote" && -n "$bridge_host" ]]; then
    if [[ "$bridge_kind" == "default" ]]; then
      if ! default_bridge_password_configured; then
        echo "[ERROR] Built-in bridge password is not configured."
        pause_and_exit 1
      fi
      bridge_password="${DEFAULT_BRIDGE_PASSWORD}"
    else
      bridge_password="$(read_secret "Bridge password for ${bridge_user}@${bridge_host}: ")"
      if [[ -z "$bridge_password" ]]; then
        echo "[ERROR] Bridge password cannot be empty."
        pause_and_exit 1
      fi
    fi
  fi

  echo "Sending: ${abs_src}"
  echo "     -> ${target_user}@${target_host}:${dest_path}"
  echo

  if [[ "$mode" == "local" || -z "$bridge_host" ]]; then
    if [[ -n "$dest_dir" ]]; then
      run_ssh_with_expect "" "" \
        ssh -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
        -p "${target_port}" "${target_user}@${target_host}" \
        "mkdir -p '${dest_dir}'"
    fi
    if [[ -d "$abs_src" ]]; then
      run_ssh_with_expect "" "" \
        scp -r -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
        -P "${target_port}" "$abs_src" "${target_user}@${target_host}:${dest_path}"
    else
      run_ssh_with_expect "" "" \
        scp -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
        -P "${target_port}" "$abs_src" "${target_user}@${target_host}:${dest_path}"
    fi
    send_exit=$?
  else
    local proxy_cmd="ssh -o StrictHostKeyChecking=accept-new -o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -W %h:%p -p ${bridge_port} ${bridge_user}@${bridge_host}"
    if [[ -n "$dest_dir" ]]; then
      run_ssh_with_expect "$bridge_password" "" \
        ssh -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
        -o "ProxyCommand=${proxy_cmd}" \
        -p "${target_port}" "${target_user}@${target_host}" \
        "mkdir -p '${dest_dir}'"
    fi
    if [[ -d "$abs_src" ]]; then
      run_ssh_with_expect "$bridge_password" "" \
        scp -r -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
        -o "ProxyCommand=${proxy_cmd}" \
        -P "${target_port}" "$abs_src" "${target_user}@${target_host}:${dest_path}"
    else
      run_ssh_with_expect "$bridge_password" "" \
        scp -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
        -o "ProxyCommand=${proxy_cmd}" \
        -P "${target_port}" "$abs_src" "${target_user}@${target_host}:${dest_path}"
    fi
    send_exit=$?
  fi

  if [[ $send_exit -eq 0 ]]; then
    echo "[OK] Sent successfully."
  else
    echo "[ERROR] Transfer failed (exit code ${send_exit})."
  fi
}

info_mode() {
  local ip=""

  print_header "Info Mode"
  ensure_ssh_client || pause_and_exit 1

  echo "SSH client : $(command -v ssh)"
  echo "Version    : $(ssh -V 2>&1)"
  echo "Pairing    : ${PAIR_WEB_BASE}"
  if default_bridge_configured; then
    echo "Built-in   : ${DEFAULT_BRIDGE_USER}@${DEFAULT_BRIDGE_HOST}:${DEFAULT_BRIDGE_SSH_PORT}"
  else
    echo "Built-in   : not configured yet"
  fi
  echo

  ip="$(primary_ipv4)"
  echo "IPv4 address:"
  if [[ -n "$ip" ]]; then
    echo "  - ${ip}"
  else
    echo "  - No IPv4 address found"
  fi
  echo

  if is_local_server_ready; then
    echo "SSH server : listening on TCP ${LOCAL_SSH_PORT}"
    echo "Ready for  : menu 1 (local send), menu 2 (remote send), or menu 4 (receive)"
  else
    echo "SSH server : not listening"
    echo "Next step  : choose menu 1 or menu 2 to let the helper prepare local SSH"
  fi

  pause_and_exit 0
}

if ! ensure_local_install; then
  echo "[WARN] quickssh could not be installed locally, but this run can continue."
  echo
fi

case "${1:-}" in
  "")
    show_menu
    ;;
  local)
    shift
    local_mode "$@"
    ;;
  remote)
    shift
    remote_mode "$@"
    ;;
  receive)
    shift
    receive_mode "$@"
    ;;
  send)
    shift
    send_mode "$@"
    ;;
  info)
    shift
    info_mode "$@"
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    usage
    ;;
esac
