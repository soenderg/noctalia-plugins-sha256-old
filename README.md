# noctalia-plugins

My plugins for [Noctalia](https://github.com/noctalia-dev/noctalia).

| Plugin | ID | Description |
| --- | --- | --- |
| [OneTPM Cert](onetpm-cert/) | `asj/onetpm-cert` | Bar icon showing the OneTPM SSH certificate status |

## Install

Add this repo as a plugin source:

```sh
noctalia msg plugins source add soenderg git https://github.com/soenderg/noctalia-plugins
```

The plugins then show up in Noctalia's plugin store (Settings → Plugins), or enable one directly:

```sh
noctalia msg plugins enable asj/onetpm-cert
```

Each plugin's README covers its setup and settings.

## Layout

This repo follows Noctalia's source format:

- Each plugin lives in a top-level directory named after the part of its id after the `/`
  (`asj/onetpm-cert` lives in `onetpm-cert/`).
- `catalog.toml` at the root lists every plugin, so Noctalia can show and compatibility-check
  them without cloning the repo.

`catalog.toml` is generated. After adding a plugin or changing a `plugin.toml`, run:

```sh
scripts/update-catalog.py
```

and commit the updated `catalog.toml`. The script also records older revisions when a plugin's
`plugin_api` goes up, so users on an older Noctalia still get the last version that works for
them. That needs the change to `plugin.toml` committed first, so run the script again after
committing a version bump.

## Development

To work on a plugin without pushing, add the checkout as a `path` source instead. Edits to
`.luau` files reload automatically:

```sh
noctalia msg plugins source add soenderg-dev path ~/src/noctalia-plugins
```
