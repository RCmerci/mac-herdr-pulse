# Herdr Pulse

A native macOS menu bar app for [Herdr](https://herdr.dev) agents across
the local session and all enabled saved SSH machines.
Click the counts to see each agent’s name, workspace, task title, and status.
Click a machine to filter the list. Click it again or choose **Show all**
to clear the filter. Hover over an agent for its full title. Click outside
the popover or press Escape to close it.

Click an agent to focus its pane on that machine and bring the Herdr
terminal forward. Run one Herdr TUI in Ghostty 1.4 and allow Herdr Pulse
to control Ghostty when macOS asks. If the TUI shows another machine,
select the target machine in the Herdr sidebar. Herdr 0.9.5 can focus
the pane on its server but cannot switch the TUI between machines via CLI.

## Run locally

Use macOS 14 or later, Swift 6, and Herdr. Tested with Herdr 0.9.5.
The app locates the CLI through `HERDR_BIN_PATH`, `PATH`, or the standard
Homebrew directories.

```sh
make run
```

This builds and opens the locally signed app at `.build/Herdr Pulse.app`.
It runs in the menu bar without a Dock icon. Quit the running app before
rebuilding. Run `make test` for the Swift tests.

## Status counts

| Menu bar order | Herdr states |
| --- | --- |
| Working | `working` |
| Needs input | `blocked` |
| Idle | `idle` and `done`. The list distinguishes completed work. |
| Unknown | `unknown`. Only shown when present. |

## Machines

Every two seconds, and when you open or refresh the popover, Herdr Pulse
reads the local socket and discovers profiles with `herdr machine list --json`.
Each enabled profile uses its own `herdr --machine <id> api snapshot` request.
Disabled profiles remain visible without being queried.

Counts include connected machines only. A slashed waveform signals missing
data. An unreachable machine shows **Disconnected** and retries automatically.
Other machines continue updating. If authentication has expired, run
`herdr machine reconnect <label>` in a terminal.

The app uses agent or terminal titles for task labels. Unnamed agents include
their pane ID. Refreshes never read terminal output or change focus.
Clicking an agent runs `herdr agent focus <pane_id>` with `--machine <id>`
for remote agents. Herdr updates attached clients and marks the tab as seen.

The default local socket is `~/.config/herdr/herdr.sock`.

For another local socket, quit Herdr Pulse and launch it from the matching
Herdr session after building.

```sh
open --env "HERDR_SOCKET_PATH=$HERDR_SOCKET_PATH" ".build/Herdr Pulse.app"
```
