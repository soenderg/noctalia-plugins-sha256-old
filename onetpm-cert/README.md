# OneTPM Cert

Shows the status of your OneTPM SSH certificate on the Noctalia bar. The icon
is white while the certificate is valid, turns yellow when it is about to expire, and turns red once
it has expired or is missing. Right click renews it.

![OneTPM Cert widget with its tooltip open](screenshot.png)

## Plugin

| Field | Value |
| --- | --- |
| ID | `asj/onetpm-cert` |
| Entries | Bar widget: `bar` |

## Requirements

- A running OneTPM agent (`onetpm-agent.service`) and `onetpmctl` on `PATH`
- `ssh-add` and `ssh-keygen` (OpenSSH)
- GNU `date`
- A terminal for the passphrase prompt (default `foot`)

## Install

Add the plugin source if you haven't already, then enable the plugin:

```sh
noctalia msg plugins source add soenderg git https://github.com/soenderg/noctalia-plugins
noctalia msg plugins enable asj/onetpm-cert
```

Then add the widget `asj/onetpm-cert:bar` to a bar section, e.g. in
`~/.local/state/noctalia/settings.toml`:

```toml
[bar.main]
end = [ "tray", "asj/onetpm-cert:bar", "clock" ]
```

## Usage

- **Hover** to see the status, Key ID, signing CA, expiry time and time remaining. If the agent has
  certificates but none from the CA in `ca_fingerprint`, the tooltip lists the CAs it found instead.
- **Left click** to check again immediately.
- **Right click** to open a terminal running `onetpmctl agent regen`. Enter the CA passphrase there.
  The terminal closes on success (stays open on failure so you can read the error), and the widget
  checks again when it closes.

## Status colors

| Color | Meaning |
| --- | --- |
| White (`ok_color`) | Valid for longer than `warn_hours` |
| Yellow (`warn_color`) | Expires within `warn_hours` |
| Red (`expired_color`) | Expired, no OneTPM certificate in the agent, or agent not reachable |

## How it works

Every `refresh_interval` seconds the widget runs the equivalent of:

```sh
SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/onetpm/agent.sock \
  ssh-add -L | grep -- -cert | ssh-keygen -L -f -
```

It reads the `Signing CA`, `Key ID` and `Valid: … to …` lines for each certificate. If
`ca_fingerprint` is set, only certificates signed by that CA count, so a certificate from another CA
cannot hide an expired OneTPM one. If several match, the one that expires last is used.

Noctalia normally runs without `SSH_AUTH_SOCK`, so the socket is set explicitly through the
`agent_socket` setting.

## Settings

| Key | Default | Description |
| --- | --- | --- |
| `warn_hours` | `2.0` | Turn yellow when the certificate expires within this many hours |
| `ca_fingerprint` | empty | Only certificates signed by this CA count; empty accepts any CA |
| `agent_socket` | `$XDG_RUNTIME_DIR/onetpm/agent.sock` | Agent socket to query; shell variables are expanded |
| `refresh_interval` | `30` | Seconds between checks |
| `terminal` | `foot` | Terminal for right click, run as `<terminal> -e sh -c '<command>'` |
| `regen_command` | `onetpmctl agent regen` | Command run in that terminal |
| `glyph` | `spy` | Bar icon |
| `ok_color` | `on_surface` | Color while valid |
| `warn_color` | `#f5c542` | Color when expiring soon |
| `expired_color` | `error` | Color when expired or missing |

By default any certificate in the agent counts. If the agent also holds certificates from other CAs,
set `ca_fingerprint` to your OneTPM CA's fingerprint. Find it on the `Signing CA:` line of this
command's output:

```sh
SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/onetpm/agent.sock \
  ssh-add -L | grep -- -cert | ssh-keygen -L -f - | grep 'Signing CA'
```

If you create a new OneTPM CA, update `ca_fingerprint`, otherwise the icon stays red.

Settings can be changed in Noctalia's plugin settings or under
`[plugin_settings."asj/onetpm-cert"]` in `settings.toml`.
