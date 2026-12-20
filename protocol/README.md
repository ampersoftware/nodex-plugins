# Nodex game protocol

> **Status: draft, version 1.** Nothing here is final until the agent ships it. Open questions are listed at the end.

The Nodex game protocol is one model of what happens on a game server, shared by every game Nodex supports. Plugins,
and the agent's own readers of server logs and queries, describe a server in it. The panel builds its live views and
statistics on it without knowing which game produced the data.

- [Principles](#principles)
- [Sources](#sources)
- [Messages](#messages)
- [The envelope](#the-envelope)
- [Shared definitions](#shared-definitions)
- [Facts](#facts)
- [State](#state)
- [Extensions](#extensions)
- [Delivery](#delivery)
- [Limits](#limits)
- [Game coverage](#game-coverage)
- [Open questions](#open-questions)

The JSON Schemas in [`schema/v1/`](schema/v1) are the normative form of this document. Where the two disagree, the
schemas win and this document is a bug.

## Principles

- **Game-agnostic core, game-specific detail.** The core vocabulary (players, sessions, teams, maps, kills, items,
  positions) means the same in every game. Detail that only one game has goes in `attributes`, or in a namespaced
  extension type, and never needs a change to the agent.
- **Facts and state.** What happened is a *fact*: append-only, stored, counted. What is true now is *state*: only the
  latest value matters. Every statistic is a query over facts. Every live view is a render of state.
- **Same model, any source.** A kill read from a server log and a kill reported by a plugin are the same message.
  Plugins add what logs can't see, such as positions and inventories.
- **Stable identities.** Players are identified across servers and games by namespaced platform ids, and each
  connection by a session id, so statistics don't depend on names or on client slots.
- **No personal data beyond what a player shows in game.** No IP addresses, no hardware ids.

## Sources

A *source* is anything that produces messages for one server:

- **Plugins** run inside the game and send messages to the agent's plugins API (`POST <url>/v1/events`).
- **Readers** run in the agent and turn what a server already exposes, such as its log stream or its query port, into
  the same messages.

A server can have several sources. For example, a Source engine server can have a log reader for kills and chat, and a
plugin for positions. A source declares the facts it produces in [`source_started`](#source_started), so the agent can
avoid counting a fact twice. See [open questions](#open-questions).

## Messages

Every message is a JSON object, the [envelope](#the-envelope), with a `type` that is one of:

| Kind | Types | Kept |
|---|---|---|
| [Fact](#facts) | `source_started`, `map_started`, `map_ended`, `round_started`, `round_ended`, `player_joined`, `player_identified`, `player_left`, `team_changed`, `player_spawned`, `chat_message`, `kill`, `objective_captured` | Forever, subject to the panel's retention |
| [State](#state) | `world_state` | Live only |
| [State](#state) | `player_inventory` | Latest value per player |
| [Extension](#extensions) | `<namespace>:<name>`, such as `tf:uber_deployed` | As a fact |

The agent also produces `server_started` and `server_stopped` for every server. A source must not send them.

## The envelope

```json
{
  "type": "kill",
  "id": "3f9c1a:1042",
  "occurred_at": "2026-12-21T18:04:11.250Z",
  "context": { "map": "cp_badlands", "match": "3f9c1a:m3", "round": "3f9c1a:r7" },
  "payload": { }
}
```

| Field | Required | Description |
|---|---|---|
| `type` | Yes | The message type. |
| `id` | Facts | Unique for the server: `<run>:<sequence>`. A source retries with the same `id`, and the agent drops a fact whose `id` it has already taken, so a retry never counts twice. State has no `id`. |
| `occurred_at` | Yes | When it happened, in UTC, RFC 3339 with milliseconds, by the source's clock. A retry keeps the time of the first attempt. |
| `context` | No | Where it happened: the current `map`, `match` and `round`. A source sends every field it knows. |
| `payload` | Yes | The type's fields, as an object. |

`<run>` is a random id a source picks each time it starts (6 to 16 characters from `[A-Za-z0-9]`), and `<sequence>`
counts up from 1 within the run. Session, match and round ids use the same run prefix, so they are unique for the
server across restarts.

## Shared definitions

### Player ids

A player's identity across servers and games, as `<platform>:<id>`:

| Platform | Form | Example |
|---|---|---|
| `steam` | SteamID64 | `steam:76561198000000000` |
| `minecraft` | UUID, lowercase, with dashes | `minecraft:069a79f4-44e9-4726-a5be-fca90e38aaf5` |
| `epic` | Epic account id | `epic:0123456789abcdef0123456789abcdef` |

A source sends a player id only once the platform has verified it, such as Steam validating the ticket. Until then the
player is known by session alone, and [`player_identified`](#player_identified) links the two.

### Sessions

A session is one connection of one player, from `player_joined` to `player_left`. Its id is `<run>:s<number>`. Every
fact about a player names the session, so a session's facts stay together even before the player is identified.

A session that never sees its `player_left` ends at the earliest of:
- the next `source_started` from the same source;
- `server_stopped`.

### Actors

Whoever or whatever takes part in a fact:

```json
{ "kind": "player", "session": "3f9c1a:s17", "id": "steam:76561198000000001", "name": "Alice", "team": "2", "position": [120.0, -870.5, 64.0] }
{ "kind": "npc", "type": "l4d2:tank", "name": "Tank", "position": [0.0, 0.0, 0.0] }
{ "kind": "world" }
```

| Field | Kinds | Description |
|---|---|---|
| `kind` | All | `player`, `npc` or `world`. |
| `session` | `player` | Required for players. |
| `id` | `player` | The player id, once known. |
| `type` | `npc` | A namespaced NPC type, such as `minecraft:zombie`. |
| `name` | `player`, `npc` | The name shown in game. |
| `team` | `player`, `npc` | A [team id](#teams). |
| `position` | `player`, `npc` | A [position](#positions). |
| `attributes` | `player`, `npc` | Game-specific detail, such as `{"class": "soldier"}`. |

### Items

Anything a player holds, uses or is hurt by, as a namespaced id with an optional name:

```json
{ "id": "tf:tf_projectile_rocket", "name": "Rocket Launcher" }
{ "id": "minecraft:diamond_sword", "name": "Diamond Sword", "count": 1 }
{ "id": "core:fall" }
```

The id is `<namespace>:<name>`, in lowercase. The namespace is the game's short name, as in the
[coverage table](#game-coverage), or `core` for causes every game shares:

| Id | Meaning |
|---|---|
| `core:fall` | Fall damage |
| `core:drown` | Drowning |
| `core:fire` | Fire or burning |
| `core:explosion` | An explosion with no other item |
| `core:environment` | Any other part of the world, such as a trigger hurt or lava |
| `core:suicide` | Killing oneself by command |
| `core:unknown` | The source can't tell |

The panel keeps a catalog per namespace for names, icons and grouping. A source sends `name` so an item reads well
before the catalog knows it.

### Teams

A team is the game's own id, as a string, such as `"2"` for RED in Team Fortress 2. [`world_state`](#world_state)
carries each team's name and colour. `"0"` means no team, in every game.

### Positions

A position is `[x, y, z]` in the game's own world units and axes. The panel maps them to an overview of the map.

### Maps

A map is the name the server loads it by, such as `cp_badlands` or `de_dust2`. Games without maps use the world's
name, such as the Valheim world or the Minecraft level name.

## Facts

### `source_started`

A source started, or restarted, on this server. It is the first fact of every run.

| Field | Required | Description |
|---|---|---|
| `source` | Yes | `{"name": "nodex-sourcemod", "version": "1.0.0"}` |
| `game` | Yes | The game's short name, as in the [coverage table](#game-coverage). |
| `produces` | Yes | The fact types the source produces. |
| `players` | No | The sessions of the players already in game when the source started, as [`player_joined`](#player_joined) payloads. They start new sessions. |

### `map_started`

| Field | Required | Description |
|---|---|---|
| `map` | Yes | The map. |
| `match` | No | The id of the match that starts with it, if the game has matches. |

### `map_ended`

| Field | Required | Description |
|---|---|---|
| `map` | Yes | The map. |
| `reason` | No | `changed`, `vote`, `timelimit`, `shutdown` or a namespaced reason. |

### `round_started`

| Field | Required | Description |
|---|---|---|
| `round` | Yes | The round's id. |
| `number` | No | The round's number in its match, from 1. |

### `round_ended`

| Field | Required | Description |
|---|---|---|
| `round` | Yes | The round's id. |
| `winner` | No | The winning team, or `"0"` for a draw. |
| `reason` | No | Game-specific, such as `tf:points_captured`. |
| `scores` | No | Each team's score after the round, as `{"2": 3, "3": 1}`. |

### `player_joined`

| Field | Required | Description |
|---|---|---|
| `session` | Yes | The new session. |
| `id` | No | The player id, if already verified. |
| `name` | Yes | The name shown in game. |

### `player_identified`

The platform verified a session's player.

| Field | Required | Description |
|---|---|---|
| `session` | Yes | The session. |
| `id` | Yes | The player id. |

### `player_left`

| Field | Required | Description |
|---|---|---|
| `session` | Yes | The session that ended. |
| `reason` | No | `disconnect`, `kick`, `ban`, `timeout` or the game's own text. |

### `team_changed`

| Field | Required | Description |
|---|---|---|
| `session` | Yes | The player's session. |
| `team` | Yes | The new team. |
| `previous` | No | The team before. |

### `player_spawned`

| Field | Required | Description |
|---|---|---|
| `player` | Yes | The player, as an [actor](#actors). |

### `chat_message`

| Field | Required | Description |
|---|---|---|
| `session` | Yes | The sender's session. |
| `message` | Yes | The text. |
| `channel` | Yes | `all`, `team` or a namespaced channel. |

### `kill`

Something killed a player or an NPC.

| Field | Required | Description |
|---|---|---|
| `victim` | Yes | The [actor](#actors) that died. |
| `attacker` | No | The actor credited with the kill. Absent, or the victim itself, for a suicide. |
| `assisters` | No | The actors credited with an assist. |
| `item` | Yes | The [item](#items) or cause that killed, `core:unknown` if the source can't tell. |
| `attributes` | No | Game-specific detail, such as `{"crit": true, "headshot": false}`. |

### `objective_captured`

| Field | Required | Description |
|---|---|---|
| `objective` | Yes | The objective's id, as in [`world_state`](#world_state). |
| `team` | Yes | The team that captured it. |
| `players` | No | The sessions credited with the capture. |

## State

State has no `id`. The agent and the panel keep only the latest value of each type, per server and per key.

### `world_state`

Everything a top-down view of the server needs, as a full snapshot. Its key is the server.

| Field | Required | Description |
|---|---|---|
| `map` | Yes | `{"name": "cp_badlands", "bounds": {"min": [x, y, z], "max": [x, y, z]}}`. `bounds` lets the panel fit a map it has no overview for. |
| `teams` | No | `[{"id": "2", "name": "RED", "color": "#b8383b", "score": 2}]` |
| `round` | No | `{"id": "3f9c1a:r7", "state": "running", "time_left": 312}` |
| `entities` | Yes | Everything on the map, as below. |

Each entity is an [actor](#actors) with an `id` that is stable while it exists, and the fields its `kind` has:

| Field | Description |
|---|---|
| `id` | Stable while the entity exists, such as `player:<session>` or `objective:cp_3`. The panel interpolates between snapshots by it. |
| `kind` | `player`, `npc`, `objective`, `building`, `projectile`, `vehicle`, `item` or a namespaced kind. The panel draws a kind it doesn't know as a plain marker. |
| `position`, `yaw` | Where it is, and where it faces in degrees. |
| `alive`, `health`, `max_health` | For anything that can die. |
| `objective` | For objectives: `{"type": "control_point", "owner": "2", "capturing": "3", "progress": 0.4, "locked": false}`. |
| `attributes` | Game-specific detail. |

### `player_inventory`

What a player holds. Its key is the player id, so a player's inventory follows them across sessions and servers of the
same game.

| Field | Required | Description |
|---|---|---|
| `player` | Yes | The player id. |
| `session` | Yes | The session it was read in. |
| `items` | Yes | `[{"slot": "primary", "item": {"id": "tf:tf_weapon_rocketlauncher", "name": "Rocket Launcher"}, "count": 1}]` |

A source sends it when the inventory changes, and no more often than once a second for each player.

## Extensions

A game's own facts use a namespaced type, `<namespace>:<name>`, such as `tf:uber_deployed` or `l4d2:witch_startled`.
The agent checks only their envelope, and treats them as facts. A type without a namespace that isn't listed in this
document is refused, so a misspelt core type fails loudly.

When an extension proves useful across games, it moves into the core under a new protocol version.

## Delivery

| Kind | How a source sends it | What the agent does |
|---|---|---|
| Facts | In order, retried on 429, 5xx and no answer, with the same `id` and `occurred_at` | Drops duplicates, stores them for the panel and streams them live |
| `world_state` | Latest only: one request at a time, a new snapshot replaces an unsent one, never retried | Streams it live, at most twice a second per server, and replays the latest to a viewer that connects |
| `player_inventory` | Latest only per player | Streams it live and keeps the latest per player |

Status codes are those of the plugins API: 204 means taken; 401 and 422 will never succeed, so drop the message; 429,
5xx and no answer can be retried.

## Limits

| Limit | Value |
|---|---|
| Request body | 16 KiB |
| `type` | 64 characters |
| Names (`name`, map names) | 128 characters |
| `chat_message.message` | 512 characters |
| `world_state.entities` | 256 entities |
| `attributes` | 32 keys; string, number, boolean or null values |

## Game coverage

What each game can produce, and from which source. *Log* and *query* are readers in the agent. This table is a plan,
not a statement of what ships today.

| Game | Short name | Mod platform | Log | Plugin adds |
|---|---|---|---|---|
| Team Fortress 2 | `tf` | SourceMod | Sessions, chat, teams, kills, rounds, captures | Positions, health, classes, objectives, inventory |
| Counter-Strike: Source | `cstrike` | SourceMod | Sessions, chat, teams, kills, rounds | Positions, health, inventory |
| Counter-Strike: Global Offensive | `csgo` | SourceMod | Sessions, chat, teams, kills, rounds | Positions, health, inventory |
| Counter-Strike 2 | `cs2` | CounterStrikeSharp | Sessions, chat, teams, kills, rounds | Positions, health, inventory |
| Day of Defeat: Source | `dod` | SourceMod | Sessions, chat, teams, kills, rounds, captures | Positions, health, classes, objectives |
| Left 4 Dead | `left4dead` | SourceMod | Sessions, chat | Kills, positions, health, inventory |
| Left 4 Dead 2 | `left4dead2` | SourceMod | Sessions, chat | Kills, positions, health, inventory |
| Counter-Strike | `cstrike_goldsrc` | AMX Mod X | Sessions, chat, teams, kills, rounds | Positions, health |
| Day of Defeat | `dod_goldsrc` | AMX Mod X | Sessions, chat, teams, kills, rounds | Positions, health, objectives |
| Team Fortress Classic | `tfc` | AMX Mod X | Sessions, chat, teams, kills | Positions, health, classes |
| Minecraft | `minecraft` | Paper, Fabric | Sessions, chat, deaths | Kills by item, positions, health, inventory |
| Valheim | `valheim` | BepInEx | Sessions, deaths | Kills, positions, health, inventory |
| Abiotic Factor | `abioticfactor` | None yet | Sessions | |

## Open questions

- **Batching.** Should `POST /v1/events` take an array of messages, so a busy server sends kills in one request rather
  than one each?
- **Several sources for one fact.** When a log reader and a plugin both produce `kill`, which one wins? Proposal: a
  plugin's `produces` takes those types over from the readers for as long as its run lasts.
- **Short names.** The table uses the Source engine's game folder names where there is one. The GoldSrc names need
  settling.
- **Breaking change.** The current `player_joined`, `player_left` and `chat_message` payloads move to this shape.
- **Retention and rollups.** How long the panel keeps raw facts, and which aggregates it keeps beyond that.
