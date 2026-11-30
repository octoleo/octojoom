#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031,SC2034,SC2317
load ../helpers/common

setup() {
  octojoom_setup
  REAL_DOCKER=''
  export REAL_DOCKER
  VDM_CONTAINER=first.vdm.dev
}

@test "disabled websites reject every service lifecycle command before invoking Compose" {
  make_joomla_container alpha ALPHA first
  local action
  for action in start stop restart redeploy; do
    run joomlaSiteLifecycle "$action"
    assert_failure
    assert_output_contains 'enable it first'
  done
  refute_command '^docker compose '
}

@test "PlantUML lifecycle passes the selected Compose file and environment straight to Docker" {
  local site=plantuml.vdm.dev
  local directory="$VDM_REPO_PATH/joomla/available/$site"
  mkdir -p "$directory"
  cat > "$directory/docker-compose.yml" <<'YAML'
services:
  diagrams:
    image: plantuml/plantuml-server:${PLANTUML_TAG}
YAML
  printf 'PLANTUML_TAG=jetty\n' > "$directory/.env"
  cp -R "$directory" "$SANDBOX/before"
  link_enabled joomla "$site"
  export PLANTUML_TAG=tomcat
  OCTOJOOM_NON_INTERACTIVE=true
  hook_command docker <<'SH'
[ "$PLANTUML_TAG" = tomcat ] || exit 10
SH

  local action
  for action in start restart redeploy stop; do
    run runJoomlaSiteAction "$site" "$action"
    assert_success
  done
  local compose="docker compose --env-file $directory/.env --file $directory/docker-compose.yml"
  assert_equal "$(cat "$STUB_DIR/commands.log")" "$(printf '%s\n' \
    "$compose up -d" "$compose restart" "$compose up -d --force-recreate" "$compose stop")"
  diff -r "$SANDBOX/before" "$directory"
}

@test "Compose uses the project's saved storage path and inherits unspecified host paths" {
  make_joomla_container first FIRST first
  link_enabled joomla "$VDM_CONTAINER"
  printf 'VDM_PROJECT_PATH=/custom/storage\n' > "$VDM_REPO_PATH/joomla/available/$VDM_CONTAINER/.env"
  export VDM_PROJECT_PATH VDM_REPO_PATH
  hook_command docker <<'SH'
[ -z "${VDM_PROJECT_PATH+x}" ] && [ -n "$VDM_REPO_PATH" ] || exit 13
SH
  run joomla__TRuST__redeploy
  assert_success
}

@test "disabled website details expose enable and retain maintenance settings" {
  make_joomla_container alpha ALPHA first
  readJoomlaSiteFacts() { VDM_SITE_ENABLED=disabled; }
  showJoomlaSiteFacts() { printf 'Website: first.vdm.dev\nEnabled: disabled\n'; }
  showJoomlaWebsiteMenu() {
    shift 2
    printf '%s\n' "$@" > "$SANDBOX/site-actions"
    printf 'back\n'
  }
  run showJoomlaWebsiteInformation first.vdm.dev true
  assert_success
  grep -qxF php-settings "$SANDBOX/site-actions"
  grep -qxF backups "$SANDBOX/site-actions"
  run ! grep -qxF stop "$SANDBOX/site-actions"
  grep -qxF back "$SANDBOX/site-actions"
  grep -qxF enable "$SANDBOX/site-actions"
}

@test "stale menu selections cannot dispatch actions against a disabled website" {
  readJoomlaSiteFacts() { VDM_SITE_ENABLED=disabled; }
  joomla__TRuST__disable() { touch "$SANDBOX/unexpected-action"; }
  joomla__TRuST__open() { touch "$SANDBOX/unexpected-action"; }
  joomla__TRuST__php() { touch "$SANDBOX/unexpected-action"; }
  joomlaSiteLifecycle() { touch "$SANDBOX/unexpected-action"; }
  local action
  for action in start stop restart redeploy disable; do
    run runJoomlaSiteAction first.vdm.dev "$action"
    assert_failure
    assert_output_contains 'enable it first'
  done
  [ ! -e "$SANDBOX/unexpected-action" ]
}

@test "a disabled website can still be explicitly enabled" {
  readJoomlaSiteFacts() { VDM_SITE_ENABLED=disabled; }
  joomla__TRuST__enable() { printf 'enabled %s\n' "$VDM_CONTAINER"; }
  run runJoomlaSiteAction first.vdm.dev enable
  assert_success
  assert_equal "$output" 'enabled first.vdm.dev'
}
