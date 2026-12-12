# Website Information

Open **Joomla Containers → Website Information**, select a website, and select an
action. The details refresh after each action. Back returns to the website list,
then the original Joomla menu. Existing Compose directories appear immediately;
no registration, conversion or additional project record is needed.

## Information and actions

The selected website opens with **keyboard focus on the actions menu**. The
initial selected item is unchanged. **Up/Down** immediately selects an action;
**Enter** activates it without first pressing Tab.

The menu shows a short website summary above the actions. It uses up to four
report lines, fewer on short terminals, and clips long summary lines with an
ellipsis. The summary does not take keyboard focus.

- **View full information**, after the service-control actions, opens the
  complete report in a separate native whiptail textbox. **Up/Down** and
  **Page Up/Page Down** scroll the report. **Tab**, then **Enter** activates its
  **Back** button; **Escape** also returns to the selected website's actions.
- **Tab** and **Shift+Tab** move between the action list and its native
  **Select** and **Back** buttons.
- **Back** or **Escape** from the actions menu leaves the selected website
  without running an action.

Whiptail owns terminal input directly for both screens. No background keyboard
relay, injected Tab, private pseudo-terminal, or runtime `script` utility is
needed. The complete report is written to a private temporary file for the
native textbox and removed when the report closes.

The dialog uses the usual 112-column width when space permits and fits inside
narrower terminals. The complete report retains all paths, URLs, image
identifiers and other details omitted from the short summary. Report length
does not reduce the action-list height. The remaining actions are reached by
scrolling the list.

The layout is recalculated whenever the website dialog opens or refreshes after
an action. Whiptail does not rearrange an already-open dialog when the terminal
is resized; close and reopen the website details after resizing.

## Website state and details

The list includes enabled and disabled websites. Enabled normally means the
enabled symlink points at that site's available directory. Git Bash can copy a
directory instead of creating a native symlink; that entry is recognized only
while its Compose file and any private `.env` match the available site. Stale
copies and incorrect links are reported as invalid. Running service state and
health are inspected separately. An unavailable Docker daemon is reported as
unavailable, not stopped. Viewing information never starts or redeploys a site.

A disabled website retains its configuration, files, logs, database tools,
backups, SSL settings, cloning, migration and deletion actions. Within the
service-control group it offers **Enable**, not Start, Stop, Restart, Redeploy
or Disable. Enabling restores those service controls. Stopping an enabled site
leaves it enabled; disabling does not hide its settings or maintenance tools.
The shared lifecycle handler and menu dispatcher reject service actions against
a disabled site, including stale selections. Individual maintenance handlers
retain their own prerequisites and safety checks.

The details show the configured and actual running image, measured PHP version,
installed Joomla version, services, document root, storage, Compose and effective
ENV paths. An image tag does not establish the installed Joomla version: the
reader checks the installed manifest. Unknown versions remain in unfiltered
inventory and are excluded from release-prefix filters.

Website, administrator and companion-tool links come from the site's router
labels and the proxy's published port, or a directly published HTTP port. A route with an unsupported expression or
an unresolved proxy port is unavailable. The information screen does not claim
that configured routes are reachable: `routable` remains `unchecked` until an
action actually checks them. General information and JSON omit credentials.
Experts can explicitly open the effective ENV file to recover saved credentials;
the menu warns when it is a shared file used by other websites.

The selected site's **Database tools**, **Change database**, and **Backups and
restore points** actions use that same site selection and return to refreshed
details. Their options and data behavior are documented in [database tools](DATABASE-TOOLS.md),
[database engines](DATABASE-ENGINES.md), and [backups](BACKUPS.md). The Joomla
menu also offers **Back up websites** for a selected group or all discovered
websites, using the same backup operation as the individual-site action.

**Change data persistence** moves website files and database storage independently
between the site's project folders and Docker named volumes. It retains the
original data for recovery and preserves the prior running state. Named volumes
are a local-testing option; complete-project migration and cold cloning require
both stores in the supported project-folder layout. See the
[persistence choices and commands](SETUP-DEFAULTS.md#change-an-existing-sites-persistence).

## Commands

The original `--type` and `--task` grammar is retained:

```bash
octojoom --type joomla --task list --short --non-interactive
octojoom --type joomla --task list --version-prefix 6.2 --output json --non-interactive
octojoom --type joomla --task info --container demo.example.test --output json --non-interactive
octojoom --type joomla --task path --container demo.example.test --non-interactive
octojoom --type joomla --task stop --container demo.example.test --non-interactive
octojoom --type joomla --task start --container demo.example.test --non-interactive
octojoom --type joomla --task restart --container demo.example.test --non-interactive
octojoom --type joomla --task redeploy --container demo.example.test --non-interactive
octojoom --type joomla --task logs --container demo.example.test --service joomlademo --tail 100 --non-interactive
```

`start` runs Compose `up -d`, `stop` runs `stop`, `restart` runs `restart`,
and `redeploy` runs `up -d --force-recreate`. These actions, enable, and bulk up
use the project's existing Compose configuration. The same commands work for
PlantUML, n8n, and other applications registered in the Joomla inventory.
Compose receives the calling shell's application variables. For Octojoom's two
host paths, `VDM_PROJECT_PATH` and `VDM_REPO_PATH`, a value in the project's
effective environment file takes precedence over the Octojoom host default.
Use `--container` to select an enabled project and add `--service` to target one
service. For example, this restarts only the worker in a custom stack.

```bash
octojoom --type joomla --task restart --container n8n_local --service worker --non-interactive
```

The same selection works with `up` and `down`. Without a selection, those two
commands operate on all enabled projects. A missing project returns an error.
Enable and disable apply to whole projects.

Logs default to the latest 100 lines of all services. `--service` selects a
configured service; `--tail` adjusts the line count and `--follow` follows live
logs. The menu uses a bounded viewer that closes back to the selected site.
Native Compose failures propagate their status.

`--task open --action website|admin|viewer|mail|directory` explicitly launches
the matching platform application. `--task shell` requires an interactive
terminal. `--task exec -- COMMAND ARGS...` passes a literal native argument array
to the selected service. Both commands use the Joomla document root when known
for that service. Other services keep their own working directory. Use
`--service` to choose among multiple services without a Joomla default.
`--task permissions` repairs modes using the original Joomla helpers at the
selected bind-mounted root; optional `--uid` and `--gid` together request an
ownership change. Headless permission repair uses noninteractive sudo.

The original whole-project repair is also available as `--task fix --project
PROJECT --uid UID --gid GID --non-interactive`. It preserves the original Joomla
and MariaDB directory repair behavior, including MariaDB's original UID/GID 999.
It requires a direct existing project and both numeric IDs before making changes.
This command does not implement a new database-engine ownership detector.

The `path` command returns a real bind-mounted host document root. A named
volume has no fabricated host path: use the selected site's container shell.
Scoped document-root settings are resolved under the actual mounted root.

## Lifecycle progress

Interactive Compose operations use the same native whiptail gauge and theme as
other OctoJoom screens. The screen shows live, deduplicated container states and
elapsed time; it does not switch to an ASCII panel. Text rows are reserved when
the gauge opens so later updates remain visible.

A read-only `config --services` query establishes the configured service count.
The gauge advances after configuration is read and as containers report the
requested lifecycle milestones (started/running, stopped, or removed). This is
service-work progress, not a time estimate or a promise of HTTP readiness. It
may wait at a stage while images download or dependencies become healthy.
Only a successful Compose exit reaches 100%. Uncounted operations still show
live status, and nested operations retain the enclosing action's stage.

The requested lifecycle operation runs once. Routine successful status output
is not replayed after the gauge closes. Warnings remain visible; errors and
cancellation preserve the full captured diagnostics and native exit status.
Headless and redirected streams retain their original behavior.

Website actions and the full report use separate native whiptail dialogs, as
described above. They do not wrap or change the Compose progress display.

## Read and isolation rules

- Each directory under `joomla/available/` can be a project, including local
  names like `n8n`. Octojoom selects the first existing file in Compose order
  (`compose.yaml`, `compose.yml`, `docker-compose.yml`, `docker-compose.yaml`).
- A project reads its own `.env` when present and falls back to `joomla/.env`.
  With `--container`, `config --config-kind env --action replace` writes a
  private file. Omit `--container` to replace the shared file.
- Inventory, logs, exec and shell inherit the same application variables as
  start and restart. Migration and data operations isolate saved values from
  shell overrides. Octojoom never sources project environment files.
- Compose JSON with optional `jq` supplies structured inspection of custom YAML.
  Without it, bounded readers recognize original Octojoom block formatting;
  unsupported facts remain unknown while the site and lifecycle stay available.
- Named-volume facts keep the logical Compose source separate from the actual
  daemon volume name. Runtime probes must use the latter and check its existence.
- PHP/webserver/alignment actions share the same selected identity and facts.
  Original clone/migration restrictions still apply to their specific operations.

## Evidence and limits

`tests/unit/site-information.bats` covers original inventory, shared and per-site
ENV isolation, nonstandard project keys and proxy ports, missing Docker, partial
and unhealthy state, named volumes, installed-version filtering, nested roots,
selected lifecycle behavior, native failures, exported-variable isolation,
menu return navigation, JSON redaction and structured custom layouts.

`native-website-ui.bats` covers native dialog selection and disabled-site
settings; `website-menu-focus.bats` covers the native actions menu and complete
report; `site-action-state.bats` covers lifecycle guards;
`compose-activity.bats` covers live status, stage progress, output and failure
handling. `tests/integration/website-terminal.sh` uses real whiptail under a Linux
pseudo-terminal, including immediate Down/Enter, unchanged default selection,
delayed startup, small terminals, native button navigation, Escape/Back,
full-report scrolling, report/action/menu return navigation, progress rendering,
suppression of keyboard echo, and terminal restoration. Site facts and actions
use sandboxed stand-ins, and progress uses a Docker stand-in; whiptail renders
the actual dialogs and handles their keyboard input.

Portable tests use sandboxed Docker stand-ins. They do not establish real route
reachability, administrator login, browser launch support or platform-specific
file-manager behavior. Real Docker lifecycle acceptance belongs to the integration
suite and its CI result, separately from portable test results.
