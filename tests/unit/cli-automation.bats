#!/usr/bin/env bats
# Each Bats test is isolated; quoted command-like inputs are intentional data.
# Runtime stand-ins below are called indirectly by the loaded application.
# shellcheck disable=SC2030,SC2031,SC2034,SC2154,SC2016,SC2317
load ../helpers/common

setup() {
  octojoom_setup
  octojoom_config
}

@test "headless: enable starts an n8n Compose project with no PHP or project storage directory" {
  local site=n8n.vdm.dev directory="$VDM_REPO_PATH/joomla/available/n8n.vdm.dev"
  mkdir -p "$directory"
  printf 'services:\n  n8n:\n    image: n8nio/n8n\n' > "$directory/docker-compose.yml"
  rmdir "$VDM_PROJECT_PATH"
  run_octojoom --container "$site" --non-interactive
  assert_success
  assert_file_exists "$VDM_REPO_PATH/joomla/enabled/$site"
  assert_command '^docker compose --file .*/enabled/n8n\.vdm\.dev/docker-compose\.yml up -d$'
  refute_file_exists "$directory/php.ini"
  [ ! -s "$STUB_DIR/dialogs.log" ]
  refute_command 'apt-get|brew|choco|dnf'
}

@test "headless: missing target fails before creating an enabled directory" {
  make_joomla_container_with_php alpha ALPHA alpha
  run_octojoom --type joomla --task enable --non-interactive
  assert_status 17
  refute_file_exists "$VDM_REPO_PATH/joomla/enabled"
  [ ! -s "$STUB_DIR/dialogs.log" ]
}

@test "headless: incomplete fresh request does not initialize a home" {
  local fresh="$SANDBOX/fresh"
  run env OCTOJOOM_HOME="$fresh" bash "$OCTOJOOM_SCRIPT" --type openssh --task setup --non-interactive
  assert_status 17
  refute_file_exists "$fresh"
  refute_command 'docker network create'
}

@test "request values: explicit false and empty permitted text remain present after reload" {
  parseCLI --secure false --extensions= --memory-limit 512M
  cliHasValue VDM_SECURE
  cliHasValue VDM_J_EXTENSIONS_URLS
  VDM_SECURE=true VDM_J_EXTENSIONS_URLS=stale VDM_memory_limit=256M
  cliApplyValues
  assert_equal "$VDM_SECURE" false
  assert_equal "$VDM_J_EXTENSIONS_URLS" ''
  assert_equal "$VDM_memory_limit" 512M
}

@test "JSON: direct flags override requests and arguments remain literal" {
  command -v jq >/dev/null || skip 'jq is optional'
  local request="$SANDBOX/request.json"
  cat >"$request" <<'JSON'
{"type":"settings","task":"remote","options":{"secure":true,"remote":"server","extensions":""},"args":["--task","info","a b","$(touch forbidden)","雪"]}
JSON
  parseCLI --secure false --input-json "$request"
  assert_equal "$VDM_SECURE" false
  assert_equal "${OCTOJOOM_ARGS[2]}" 'a b'
  assert_equal "${OCTOJOOM_ARGS[3]}" '$(touch forbidden)'
  assert_equal "${OCTOJOOM_ARGS[4]}" '雪'
  cliHasValue VDM_J_EXTENSIONS_URLS
  refute_file_exists forbidden
}

@test "JSON: invalid schema and unknown options are rejected" {
  command -v jq >/dev/null || skip 'jq is optional'
  local request="$SANDBOX/request.json" content
  for content in '{"options":{"typo":"x"}}' '{"options":{"service":""}}' '{"args":[12]}' '{"extra":true}' '{"options":{"enable":"maybe"}}' '{"options":{"domain":"bad\u0000name"}}'; do
    printf '%s' "$content" >"$request"
    run parseCLI --input-json "$request"
    assert_status 17
  done
}

@test "JSON: successful data and failure each produce one envelope" {
  command -v jq >/dev/null || skip 'jq is optional'
  run_octojoom --type settings --task paths --output json --non-interactive
  assert_success
  printf '%s' "$output" | jq -e '.success and .task == "paths" and (.data | contains("Compose:"))'
  # Bats merges stderr; inspect stdout independently for failure transport.
  run bash -c '"$1" --type joomla --task invalid --output json --non-interactive 2>"$2"' _ "$OCTOJOOM_SCRIPT" "$SANDBOX/error"
  assert_status 17
  printf '%s' "$output" | jq -e '.success == false and .exit_status == 17'
  assert_file_contains "$SANDBOX/error" 'Unsupported container type or task'
}

@test "headless: OpenSSH setup consumes literal supplied key and mount directories" {
  mkdir -p "$SANDBOX/keys/team" "$VDM_PROJECT_PATH/app"
  run_octojoom --type openssh --task setup --non-interactive --domain example.test \
    --username deploy --key deploy --port 2239 --uid 1000 --gid 1000 \
    --ssh-keys "$SANDBOX/keys/team" --mount-base "$VDM_PROJECT_PATH" --mount-dirs app
  assert_success
  assert_file_exists "$VDM_REPO_PATH/openssh/available/deploy.example.test/docker-compose.yml"
  assert_file_contains "$VDM_REPO_PATH/openssh/.env" 'PUBLIC_KEY_DIR='
  [ ! -s "$STUB_DIR/dialogs.log" ]
}

@test "configuration: path and read honor a site's effective private environment" {
  make_joomla_container_with_php alpha ALPHA alpha
  printf 'VDM_ALPHA_DB="private"\n' >"$VDM_REPO_PATH/joomla/available/alpha.vdm.dev/.env"
  run_octojoom --type joomla --task config --container alpha.vdm.dev --config-kind env --action read --non-interactive
  assert_success
  assert_output_contains 'private'
  [ ! -s "$STUB_DIR/dialogs.log" ]
}

@test "configuration: invalid replacement leaves the original untouched" {
  local before
  before=$(cat "$VDM_SRC_PATH/.env")
  printf 'bad=$(touch injected)\n' >"$SANDBOX/bad.env"
  run_octojoom --type settings --task config --action replace --file "$SANDBOX/bad.env" --non-interactive
  assert_status 17
  assert_equal "$(cat "$VDM_SRC_PATH/.env")" "$before"
  refute_file_exists injected
}

@test "domains: add and delete operate on exact domain entries" {
  run_octojoom --type domains --task add --domain example.test --non-interactive
  assert_success
  run_octojoom --type domains --task add --domain other.test --non-interactive
  assert_success
  run_octojoom --type domains --task delete --domain example.test --non-interactive
  assert_success
  assert_equal "$(cat "$VDM_SRC_PATH/.domains")" other.test
  [ ! -s "$STUB_DIR/dialogs.log" ]
}

@test "completion: discovery reads local names without Docker, dialogs or config writes" {
  make_joomla_container_with_php alpha ALPHA alpha
  run_octojoom --complete --container a joomla
  assert_success
  assert_equal "$output" alpha.vdm.dev
  [ ! -s "$STUB_DIR/commands.log" ]
  [ ! -s "$STUB_DIR/dialogs.log" ]
  run env OCTOJOOM_HOME="$SANDBOX/absent" bash "$OCTOJOOM_SCRIPT" --complete --task c joomla
  assert_success
  assert_output_contains clone
  refute_file_exists "$SANDBOX/absent"
}

@test "completion: installation is idempotent and a fresh Bash activates it" {
  printf '# existing shell configuration\n' >"$VDM_HOME_PATH/.bashrc"
  installShellIntegration
  installShellIntegration
  assert_equal "$(grep -c '# octojoom shell integration' "$VDM_HOME_PATH/.bashrc")" 1
  run env HOME="$VDM_HOME_PATH" bash --noprofile --rcfile "$VDM_HOME_PATH/.bashrc" -ic 'complete -p octojoom; declare -F octojoom_cd'
  assert_success
  assert_output_contains '_octojoom_complete octojoom'
  assert_output_contains 'octojoom_cd'
  removeShellIntegration
  assert_file_contains "$VDM_HOME_PATH/.bashrc" '# existing shell configuration'
  refute_file_contains "$VDM_HOME_PATH/.bashrc" '# octojoom shell integration'
  refute_file_exists "$VDM_HOME_PATH/.local/share/bash-completion/completions/octojoom"
}

@test "completion: every documented option is supplied without secret values" {
  run cliOptionNames
  assert_success
  assert_output_contains --memory-limit
  assert_output_contains --nginx-config
  assert_output_contains --remove-data
}

@test "completion: existing login precedence remains intact" {
  printf '# user login settings\n' >"$VDM_HOME_PATH/.profile"
  printf '# user shell settings\n' >"$VDM_HOME_PATH/.bashrc"
  installShellIntegration
  refute_file_exists "$VDM_HOME_PATH/.bash_profile"
  assert_file_contains "$VDM_HOME_PATH/.profile" 'BASH_VERSION'
  assert_file_contains "$VDM_HOME_PATH/.profile" '# user login settings'
  removeShellIntegration
  assert_file_contains "$VDM_HOME_PATH/.bashrc" '# user shell settings'
  assert_file_contains "$VDM_HOME_PATH/.profile" '# user login settings'
  refute_file_contains "$VDM_HOME_PATH/.profile" '# octojoom shell integration'
}

@test "completion: installation and removal preserve an existing bashrc symlink" {
  printf '# user shell settings\n' >"$VDM_HOME_PATH/shell-rc"
  # Git Bash can implement ln -s by copying when native symlinks are unavailable.
  # Detect fixture support before calling the application, not after its edits.
  if ! ln -s "$VDM_HOME_PATH/shell-rc" "$VDM_HOME_PATH/.bashrc" || [ ! -L "$VDM_HOME_PATH/.bashrc" ]; then
    skip 'The test filesystem does not support native symlinks'
  fi
  installShellIntegration
  [ -L "$VDM_HOME_PATH/.bashrc" ]
  assert_file_contains "$VDM_HOME_PATH/.bashrc" '# user shell settings'
  removeShellIntegration
  [ -L "$VDM_HOME_PATH/.bashrc" ]
  assert_file_contains "$VDM_HOME_PATH/.bashrc" '# user shell settings'
  refute_file_contains "$VDM_HOME_PATH/.bashrc" '# octojoom shell integration'
}

@test "headless: explicit Cloudflare selection survives the shared question helper" {
  parseCLI --non-interactive --cloudflare true
  setSecureCloudflareState traefik
  assert_equal "$VDM_SECURE_CLOUDFLARE" true
  [ ! -s "$STUB_DIR/dialogs.log" ]
}

@test "headless: Traefik setup reuses a saved email without requesting it again" {
  mkdir -p "$VDM_REPO_PATH/traefik"
  printf 'VDM_SECURE_EMAIL="admin@example.test"\n' >"$VDM_REPO_PATH/traefik/.env"
  run_octojoom --type traefik --task setup --domain example.test --secure true --non-interactive
  assert_success
  assert_file_exists "$VDM_REPO_PATH/traefik/docker-compose.yml"
  [ ! -s "$STUB_DIR/dialogs.log" ]
}

@test "configuration: a new Compose project name is saved without touching live containers" {
  make_joomla_container_with_php alpha ALPHA alpha
  local original="$VDM_REPO_PATH/joomla/available/alpha.vdm.dev/docker-compose.yml"
  printf 'name: replacement-project\n' >"$SANDBOX/replacement.yml"
  cat "$original" >>"$SANDBOX/replacement.yml"
  cp "$original" "$SANDBOX/original.yml"
  VDM_CONTAINER_TYPE=joomla VDM_CONTAINER=alpha.vdm.dev VDM_ACTION=replace
  VDM_CONFIG_KIND=compose VDM_INPUT_FILE="$SANDBOX/replacement.yml"
  runContainerCompose() {
    printf '%s\n' "$*" >>"$STUB_DIR/config-calls"
    case " $* " in
      *' config '*)
        if grep -q '^name:' "$2"; then sed -n '/^name:/p' "$2"
        else printf 'name: alpha-vdm-dev\n'; fi;;
    esac
  }
  run cliConfiguration
  assert_success
  assert_output_contains 'Project changed from alpha-vdm-dev to replacement-project'
  cmp "$original" "$SANDBOX/replacement.yml"
  cmp "$original".backup.* "$SANDBOX/original.yml"
  refute_file_contains "$STUB_DIR/config-calls" ' ps '
  refute_file_contains "$STUB_DIR/config-calls" ' up '
  [ -z "$(find "${original%/*}" -name '*.candidate.*')" ]
}

@test "configuration: application environment variables are accepted when repairing a broken project" {
  make_joomla_container_with_php alpha ALPHA alpha
  local directory="$VDM_REPO_PATH/joomla/available/alpha.vdm.dev"
  printf 'BROKEN ORIGINAL\n' >"$directory/.env"
  printf 'N8N_HOST=n8n.example.test\n' >"$SANDBOX/replacement.env"
  VDM_CONTAINER_TYPE=joomla VDM_CONTAINER=alpha.vdm.dev VDM_ACTION=replace
  VDM_CONFIG_KIND=env VDM_INPUT_FILE="$SANDBOX/replacement.env"
  runContainerCompose() {
    printf '%s\n' "$*" >>"$STUB_DIR/config-calls"
    grep -q '^N8N_HOST=' "$1" || return 14
    printf 'name: n8n\n'
  }
  run cliConfiguration
  assert_success
  assert_output_contains 'Previous configuration could not be inspected'
  cmp "$directory/.env" "$SANDBOX/replacement.env"
  refute_file_contains "$STUB_DIR/config-calls" ' ps '
  refute_file_contains "$STUB_DIR/config-calls" ' up '
  printf 'INVALID REPLACEMENT\n' >"$SANDBOX/replacement.env"
  run cliConfiguration
  assert_status 14
  assert_file_contains "$directory/.env" 'N8N_HOST=n8n.example.test'
}

@test "configuration: running services are discovered using only the original published files" {
  make_joomla_container_with_php alpha ALPHA alpha
  local directory="$VDM_REPO_PATH/joomla/available/alpha.vdm.dev" kind
  for kind in compose env; do
    VDM_CONTAINER_TYPE=joomla VDM_CONTAINER=alpha.vdm.dev VDM_ACTION=replace VDM_CONFIG_KIND="$kind"
    if [ "$kind" = compose ]; then
      cp "$directory/docker-compose.yml" "$SANDBOX/replacement"
    else
      cp "$VDM_REPO_PATH/joomla/.env" "$SANDBOX/replacement"
    fi
    printf '\n# replacement marker\n' >>"$SANDBOX/replacement"
    VDM_INPUT_FILE="$SANDBOX/replacement"
    runContainerCompose() {
      printf '%s\n' "$*" >>"$STUB_DIR/config-calls"
      case " $* " in
        *' config --services '*) printf 'joomlaalpha\n';;
        *' config '*) printf 'name: alpha-vdm-dev\n';;
        *' ps '*)
          [[ "$1" != *'.candidate.'* && "$2" != *'.candidate.'* ]] || return 12
          if [ "$VDM_CONFIG_KIND" = env ]; then ! grep -q 'replacement marker' "$1" || return 13
          else ! grep -q 'replacement marker' "$2" || return 13; fi
          printf 'joomlaalpha\nremoved-service\n';;
        *' up '*)
          if [ "$VDM_CONFIG_KIND" = env ]; then grep -q 'replacement marker' "$1"
          else grep -q 'replacement marker' "$2"; fi;;
      esac
    }
    run cliConfiguration
    assert_success
    if [ "$kind" = compose ]; then
      assert_file_contains "$directory/docker-compose.yml" 'replacement marker'
      # Restore for the second iteration's original-state assertion.
      sed '/replacement marker/d' "$directory/docker-compose.yml" >"$SANDBOX/reset"
      cp "$SANDBOX/reset" "$directory/docker-compose.yml"
    else
      assert_file_contains "$directory/.env" 'replacement marker'
      refute_file_contains "$VDM_REPO_PATH/joomla/.env" 'replacement marker'
    fi
  done
  assert_equal "$(grep -c ' up -d --no-deps joomlaalpha$' "$STUB_DIR/config-calls")" 2
  assert_file_contains "$STUB_DIR/config-calls" "--project-directory $directory ps"
  refute_file_contains "$STUB_DIR/config-calls" ' up -d --no-deps mariadbalpha'
}

@test "configuration: failed refresh restores the shared fallback and first-time creation needs no shared file" {
  local directory="$VDM_REPO_PATH/joomla/available/jobs.example.test" shared="$VDM_REPO_PATH/joomla/.env"
  mkdir -p "$directory"
  printf 'services:\n  queue:\n    image: busybox\n' > "$directory/compose.yaml"
  printf 'APP=shared\n' > "$shared"
  # Simulate a Git Bash enabled copy, which must follow the original on both outcomes.
  local enabled="$VDM_REPO_PATH/joomla/enabled/jobs.example.test"
  OS_NUMBER=3
  mkdir -p "${enabled%/*}"
  cp -R "$directory" "$enabled"
  VDM_CONTAINER_TYPE=joomla VDM_CONTAINER=jobs.example.test VDM_ACTION=replace
  VDM_CONFIG_KIND=env VDM_INPUT_FILE="$SANDBOX/job.env"
  printf 'APP=private\n' > "$VDM_INPUT_FILE"
  runContainerCompose() {
    case " $* " in
      *' config --services '*|*' ps '*) printf 'queue\n';;
      *' config '*) printf 'name: jobs\n';;
      *' up '*) printf '%s\n' "$1" >> "$STUB_DIR/refresh"; [ "$1" != "$directory/.env" ] || return 9;;
    esac
  }
  run cliConfiguration
  assert_status 9
  refute_file_exists "$directory/.env"
  refute_file_exists "$enabled/.env"
  assert_equal "$(cat "$shared")" 'APP=shared'
  assert_equal "$(cat "$STUB_DIR/refresh")" "$(printf '%s\n' "$directory/.env" "$shared")"
  rm "$shared"
  runContainerCompose() { [[ " $* " == *' ps '* ]] || printf 'name: jobs\n'; }
  run cliConfiguration
  assert_success
  cmp "$directory/.env" "$VDM_INPUT_FILE"
  cmp "$enabled/.env" "$VDM_INPUT_FILE"
  assert_equal "$(getJoomlaSiteEnabledState "$VDM_CONTAINER")" enabled
}

@test "configuration: stopped sites stay stopped and failed running updates restore previous content" {
  make_joomla_container_with_php alpha ALPHA alpha
  local original="$VDM_REPO_PATH/joomla/available/alpha.vdm.dev/docker-compose.yml"
  cp "$original" "$SANDBOX/original.yml"
  cp "$original" "$SANDBOX/replacement.yml"
  printf '\n# replacement marker\n' >>"$SANDBOX/replacement.yml"
  VDM_CONTAINER_TYPE=joomla VDM_CONTAINER=alpha.vdm.dev VDM_ACTION=replace
  VDM_CONFIG_KIND=compose VDM_INPUT_FILE="$SANDBOX/replacement.yml"
  runContainerCompose() {
    printf '%s\n' "$*" >>"$STUB_DIR/config-calls"
    case " $* " in *' config '*) printf 'name: alpha-vdm-dev\n';; esac
  }
  run cliConfiguration
  assert_success
  refute_file_contains "$STUB_DIR/config-calls" ' up '
  cp "$SANDBOX/original.yml" "$original"
  runContainerCompose() {
    printf '%s\n' "$*" >>"$STUB_DIR/config-calls"
    case " $* " in
      *' config --services '*) printf 'joomlaalpha\n';;
      *' config '*) printf 'name: alpha-vdm-dev\n';;
      *' ps '*) printf 'joomlaalpha\n';;
      *' up '*) if grep -q 'replacement marker' "$2"; then return 9; fi;;
    esac
  }
  run cliConfiguration
  assert_status 9
  cmp "$original" "$SANDBOX/original.yml"
  assert_equal "$(grep -c ' up -d --no-deps joomlaalpha$' "$STUB_DIR/config-calls")" 2
}

@test "ordinary setup starts its own site beside custom configuration and a broken registration" {
  octojoom_config 'VDM_memory_limit=384M'
  printf '%s\n' 'TZ=Africa/Windhoek' >> "$VDM_SRC_PATH/.env"
  local neighbor="$VDM_REPO_PATH/joomla/available/broken.vdm.dev"
  mkdir -p "$neighbor"
  printf 'services: [\n' > "$neighbor/docker-compose.yml"
  local shared="$VDM_REPO_PATH/joomla/.env"
  printf '%s\n' 'TZ=Africa/Windhoek' 'custom settings kept verbatim' > "$shared"
  cp "$shared" "$SANDBOX/original-env"

  hook_command docker <<'DOCKER'
case "$1" in
  ps|inspect) exit 67 ;;
  run) if [[ " $* " == *' --entrypoint sh '* ]]; then printf '%s\n' '{"joomla":"5.3.0","flavor":"apache","ini_dir":"/usr/local/etc/php/conf.d"}'; fi ;;
  compose) if [ -x "${REAL_DOCKER:-}" ] && [[ " $* " == *' config '* ]]; then exec "$REAL_DOCKER" "$@"; fi ;;
  info|network) : ;;
  *) exit 66 ;;
esac
exit 0
DOCKER
  run_octojoom --type joomla --task setup --key alpha --domain vdm.dev --image-tag 5.3 \
    --enable true --auto-install false --non-interactive
  assert_success
  local site="$VDM_REPO_PATH/joomla/available/alpha.vdm.dev"
  assert_file_exists "$site/docker-compose.yml"
  assert_file_exists "$site/.env"
  assert_file_exists "$VDM_REPO_PATH/joomla/enabled/alpha.vdm.dev/docker-compose.yml"
  assert_file_contains "$VDM_PROJECT_PATH/alpha/php.ini" 'memory_limit = 384M'
  assert_command 'docker compose .*alpha.vdm.dev/.* up -d'
  refute_command 'broken.vdm.dev|openssh_gateway'
  cmp "$SANDBOX/original-env" "$shared"
  assert_file_contains "$VDM_SRC_PATH/.env" 'TZ=Africa/Windhoek'
}
