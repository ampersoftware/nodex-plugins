<p align="center">
  <img src="art/nodex_github.png" alt="Nodex">
</p>

<p align="center">
  <strong>Game-server plugins that report players and chat to the Nodex agent.</strong>
</p>

<p align="center">
  <a href="https://github.com/ampersoftware/nodex-plugins/actions/workflows/run-tests.yml"><img src="https://github.com/ampersoftware/nodex-plugins/actions/workflows/run-tests.yml/badge.svg" alt="Tests"></a>
  <a href="https://github.com/ampersoftware/nodex-plugins/actions/workflows/sourcemod.yml"><img src="https://github.com/ampersoftware/nodex-plugins/actions/workflows/sourcemod.yml/badge.svg" alt="SourceMod"></a>
  <a href="https://github.com/ampersoftware/nodex-plugins/releases"><img src="https://img.shields.io/github/v/release/ampersoftware/nodex-plugins" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
</p>

<p align="center">
  <a href="#plugins">Plugins</a> ·
  <a href="#installation">Installation</a> ·
  <a href="#plugins-api">Plugins API</a> ·
  <a href="#contributing">Contributing</a>
</p>

---

Nodex is a control panel for running dedicated game servers on your own hardware. The agent on each node runs the servers, but it only sees them from the outside, through their consoles and query ports. These plugins run inside the game. They report players joining and leaving, and chat, to the agent, which passes it on to the panel.

# Documentation

Public documentation is available [here](https://docs.nodexpanel.com). Each plugin documents its events and setup in its own directory.

# Plugins

| Plugin                   | Platform       | Games           |
| ------------------------ | -------------- | --------------- |
| [`sourcemod`](sourcemod) | SourceMod 1.12 | Team Fortress 2 |

# Installation

Download the latest release for your platform from the [releases](https://github.com/ampersoftware/nodex-plugins/releases) page and extract it into the server's game directory. The SourceMod release, for example, bundles the [REST in Pawn](https://github.com/ErikMinekus/sm-ripext) extension it depends on:

```shell
unzip nodex-sourcemod-<version>.zip -d tf/
```

The plugin needs no configuration of its own. The agent gives it the API's address and this server's token every time the server starts.

# Plugins API

Every plugin speaks the same API: the agent's plugins API, which only the servers on its node can reach. Each request reports one event and carries the server's token as a bearer token. The token is `<server id>.<secret>`, is replaced every time the server starts, and is revoked once the server is offline:

```
POST <url>/v1/events
Authorization: Bearer <token>
Content-Type: application/json

{"type": "player_joined", "payload": {"name": "Alice", "id": "76561197960287930"}}
```

The agent knows the following events. It ignores payload fields it doesn't know, and accepts a body of at most 16 KB:

| Type            | Payload                                                                                                                                |
| --------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `player_joined` | `name` (up to 128 characters, required), `id` (up to 128 characters, optional: an id that outlives a name change, such as a SteamID64) |
| `player_left`   | `name`, `id`                                                                                                                           |
| `chat_message`  | `name`, `id`, `message` (up to 2048 characters, required)                                                                              |

What the agent's answer tells a plugin to do:

| Status            | Meaning                                               | The plugin should |
| ----------------- | ----------------------------------------------------- | ----------------- |
| 204               | The event was taken                                   | send the next one |
| 401               | The token is not this server's current one            | drop the event    |
| 422               | The type is unknown, or the payload does not validate | drop the event    |
| 429               | The server sent more than 600 requests in a minute    | retry later       |
| 5xx, or no answer | The agent could not take it                           | retry later       |

# Contributing

Issues and pull requests are welcome. [`CONTRIBUTING.md`](CONTRIBUTING.md) covers setting up, the checks every pull request must pass and the conventions the plugins follow. In short, for the SourceMod plugin:

```shell
go install github.com/ampersoftware/sptest/cmd/sptest@latest
sptest test sourcemod/scripting/...   # the first run downloads the SourceMod 1.12 toolchain
```

To report a security issue, follow [`SECURITY.md`](SECURITY.md) instead of opening an issue.

# License

The plugins are open source under the [MIT license](LICENSE).

# Acknowledgements

The plugins are not affiliated with AlliedModders or Valve. SourceMod and SourcePawn are the work of [AlliedModders](https://www.sourcemod.net/). The SourceMod plugin talks HTTP through [REST in Pawn](https://github.com/ErikMinekus/sm-ripext) and is tested with [sptest](https://github.com/ampersoftware/sptest).
