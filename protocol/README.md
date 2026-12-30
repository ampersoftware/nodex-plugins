# Nodex game protocol

> **Status: draft, version 1.** Nothing here is final until the agent ships it. Open questions are listed at the end.

The Nodex game protocol is one model of what happens on a game server, shared by every game Nodex supports. Plugins, and
the agent's own readers of server consoles, describe a server in it. The panel builds its live views and statistics on
it
without knowing which game produced the data.

This document defines the format. [`examples/`](examples/README.md) explains it further and shows every event and world
update for each game.

- [Principles](#principles)
- [Reporters](#reporters)
- [Events](#events)
- [Actors](#actors)
- [Ids](#ids)
- [Event types](#event-types)
- [World](#world)
- [Delivery](#delivery)
- [Limits](#limits)
- [Game coverage](#game-coverage)
- [Open questions](#open-questions)

## Principles

- **Game-agnostic core, game-specific detail.** Players, teams, maps, rounds and kills mean the same in every game.
  Detail
  only one game has goes in `attributes` or in an event type of its own, and never needs a change to the agent.
- **Events and the world.** What happened is an event: it is stored and counted. What is true right now is the world:
  only
  the latest state matters.
- **The game's own ids and names.** Nothing is converted or prefixed.
- **Unknown is left out.** A field is never empty, zero or made up.
- **No personal data beyond what a player shows in the game.** No IP addresses and no hardware ids. Private messages are
  sent unless the server's owner turned that off.

## Reporters

A *reporter* is anything that sends messages for one server:

- **Plugins** run inside the game and call the agent's plugins API.
- **Readers** run in the agent and turn what a server already shows, such as its console, into the same events.

A server can have both. For as long as a plugin's run lasts, the types in its `produces` are taken only from it, so
nothing is counted twice.

## Events

The body of `POST /v1/events`, one event for each request:

```json
{
  "type": "map_started",
  "id": "3f9c1a6752365bae:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "cp_badlands" },
  "payload": { "map": "cp_badlands" }
}
```

| Field         | Required | Description                                                                                                                                  |
|---------------|----------|----------------------------------------------------------------------------------------------------------------------------------------------|
| `type`        | Yes      | One of the [event types](#event-types).                                                                                                      |
| `id`          | Yes      | `<run>:<sequence>`. The run is 16 random lowercase hexadecimal characters, new each time the reporter starts. The sequence counts up from 1. |
| `occurred_at` | Yes      | When it happened, in UTC, RFC 3339. Fractions of a second are optional.                                                                      |
| `context`     | No       | The `map` and, only from `round_started` to `round_ended`, the number of the `round`.                                                        |
| `payload`     | Yes      | The type's fields, as an object.                                                                                                             |

All of it is set when the event happens. A retry sends exactly the same body.

## Actors

Whoever took part in an event, a person or not:

```json
{ "entity": "-2145386493", "class": "player", "id": "76561198000000001", "name": "Alice", "team": "2" }
```

| Field    | Description                                                                              |
|----------|------------------------------------------------------------------------------------------|
| `entity` | Its key in the [world](#world). Left out where the body doesn't matter, such as in chat. |
| `class`  | The game's own name for what it is.                                                      |
| `id`     | The player id. Only for people, and only once the platform has validated them.           |
| `name`   | The name shown in the game. A player always has one.                                     |
| `team`   | The game's own team id.                                                                  |
| `bot`    | `true` for a player the game controls.                                                   |

## Ids

- Ids are strings, also when they are numbers, and are only compared, never taken apart.
- A **player id** is the persistent account id in the game's own format, never a connection or slot number. It is unique
  only within its game.
- An **entity key** is the engine's own for a live entity, in a form that is not reused at once. It means nothing after
  the
  entity is gone, and a player can get a new one when they respawn.

## Event types

A type every game can share has a plain name and is listed here. One only a single game has is `<short name>:<name>`,
such
as `tf:uber_deployed`, and its payload is up to the game.

The agent answers 422, and the panel never sees the event, when:

- the type is neither listed here nor one of a single game;
- the payload of a type listed here lacks a required field, or has one of the wrong kind or over its [limit](#limits).

A field that is not listed here is not passed on, so game-specific detail belongs in `attributes`. The payload of a type
of a single game is passed on as it is, and only has to be an object.

### `reporter_started`

A reporter started, or restarted, on this server. It is the first event of every run, and has no `context`.

| Field      | Required | Description                                                                               |
|------------|----------|-------------------------------------------------------------------------------------------|
| `reporter` | Yes      | `{"name": "nodex-sourcemod", "version": "1.0.0"}`                                         |
| `game`     | Yes      | The game's short name, as in the [coverage table](#game-coverage).                        |
| `produces` | Yes      | Every event type the reporter can send, and `world` if it keeps the live [world](#world). |
| `players`  | Yes      | The players already connected, as actors. They send no `player_joined`.                   |

### `map_started`

The server loaded a map.

| Field  | Required | Description                                                                 |
|--------|----------|-----------------------------------------------------------------------------|
| `map`  | Yes      | The name the server loads it by, or the world's name in games without maps. |
| `mode` | No       | How the game is played, by the game's own name, such as `mvm`.              |

### `map_ended`

The server is leaving a map.

| Field | Required | Description |
|-------|----------|-------------|
| `map` | Yes      | The map.    |

### `round_started`

A round went live.

| Field        | Required | Description                                                                 |
|--------------|----------|-----------------------------------------------------------------------------|
| `round`      | Yes      | Its number on this map, from 1. An attempt that is repeated is a new round. |
| `attributes` | No       | Such as `{"wave": 3, "waves": 7}`.                                          |

### `round_ended`

A round was decided.

| Field        | Required | Description                                         |
|--------------|----------|-----------------------------------------------------|
| `round`      | Yes      | Its number.                                         |
| `winner`     | No       | The winning team.                                   |
| `reason`     | No       | Why it ended, such as `all_points_captured`.        |
| `scores`     | No       | Every team's score **after** the round, by team id. |
| `attributes` | No       | Game-specific detail.                               |

### `player_joined`

A player connected. It is not sent again on a map change.

| Field    | Required | Description                         |
|----------|----------|-------------------------------------|
| `player` | Yes      | The player, as an [actor](#actors). |

### `player_left`

A player disconnected.

| Field    | Required | Description                         |
|----------|----------|-------------------------------------|
| `player` | Yes      | The player, as an [actor](#actors). |
| `reason` | No       | The game's own text.                |

### `team_changed`

A player changed team.

| Field      | Required | Description                         |
|------------|----------|-------------------------------------|
| `player`   | Yes      | The player, as an [actor](#actors). |
| `team`     | Yes      | The new team.                       |
| `previous` | No       | The team before, if there was one.  |

### `player_spawned`

A player entered the game world alive.

| Field        | Required | Description                                   |
|--------------|----------|-----------------------------------------------|
| `player`     | Yes      | The player, as an [actor](#actors).           |
| `world`      | No       | The dimension, in games with several at once. |
| `attributes` | No       | Game-specific detail.                         |

### `player_inventory`

What a player holds changed. It carries the whole inventory and replaces the one before. A reporter sends it at most
once
every 10 seconds for each player.

| Field    | Required | Description                                                                                                        |
|----------|----------|--------------------------------------------------------------------------------------------------------------------|
| `player` | Yes      | The player, as an [actor](#actors).                                                                                |
| `items`  | Yes      | Each with `slot` and `class`, and if they apply `name`, `count` and `attributes`. Empty if the player has nothing. |

### `chat_message`

Someone wrote in the chat.

| Field         | Required | Description                                                                                      |
|---------------|----------|--------------------------------------------------------------------------------------------------|
| `player`      | No       | Who wrote it. Left out when the server itself did.                                               |
| `target_type` | Yes      | Who could read it: `all`, `team`, `admins`, `player`, or a game's own, such as `valheim:nearby`. |
| `target_id`   | No       | For `team`, the team id. For `player`, the recipient's player id, left out if they have none.    |
| `message`     | Yes      | The text.                                                                                        |
| `attributes`  | No       | Such as `{"command": "sm_say"}` for a message written with a command.                            |

### `kill`

A player killed, or was killed. Creatures killing each other are not reported.

| Field        | Required | Description                                                                                  |
|--------------|----------|----------------------------------------------------------------------------------------------|
| `victim`     | Yes      | The actor that died.                                                                         |
| `attacker`   | No       | The actor credited with it. Left out if nobody is, and the victim again if the game says so. |
| `assisters`  | No       | The actors credited with an assist.                                                          |
| `weapon`     | No       | The game's own name for what killed.                                                         |
| `cause`      | No       | The game's own name for how, where no weapon explains it, such as `minecraft:fall`.          |
| `attributes` | No       | Such as `{"headshot": true}`.                                                                |

### `objective_captured`

A team captured something.

| Field       | Required | Description                      |
|-------------|----------|----------------------------------|
| `objective` | Yes      | Its entity key, as in the world. |
| `name`      | No       | Its name.                        |
| `team`      | Yes      | The team that captured it.       |
| `players`   | No       | The players credited with it.    |

## World

What is on the map right now, for the live view. The agent keeps only the latest world, in memory.

- `PUT /v1/world` replaces it. A plugin sends it when it starts, when the map changes and after a 409.
- `PATCH /v1/world` changes it, as a [JSON Merge Patch](https://www.rfc-editor.org/rfc/rfc7396): objects are merged,
  arrays
  and values are replaced, and `null` removes. The map can't be patched.

| Field      | Required | Description                                                                                                                                     |
|------------|----------|-------------------------------------------------------------------------------------------------------------------------------------------------|
| `map`      | Yes      | The map.                                                                                                                                        |
| `mode`     | No       | As in [`map_started`](#map_started).                                                                                                            |
| `teams`    | No       | By team id: `name`, `color` as `#rrggbb`, `score`.                                                                                              |
| `round`    | No       | `number`, `state`, `ends_at` as a point in time, `attributes`. The state is `waiting`, `setup`, `running`, `overtime`, `ended` or a game's own. |
| `entities` | Yes      | By entity key, as below.                                                                                                                        |

An entity:

| Field                           | Required       | Description                                                                                            |
|---------------------------------|----------------|--------------------------------------------------------------------------------------------------------|
| `kind`                          | Yes            | `player`, `npc`, `building`, `projectile`, `vehicle`, `objective` or `item`.                           |
| `class`                         | Yes            | The game's own name for what it is.                                                                    |
| `position`                      | Yes            | `[x, y, z]` in the game's own units and axes.                                                          |
| `yaw`                           | No             | Where it faces, in degrees, as the game counts them.                                                   |
| `player`                        | For players    | `name` and, for a person, `id`.                                                                        |
| `bot`                           | No             | `true` for a player the game controls.                                                                 |
| `name`, `team`                  | No             | If it has them.                                                                                        |
| `world`                         | No             | The dimension, in games with several at once.                                                          |
| `alive`, `health`, `max_health` | No             | For anything that can die.                                                                             |
| `objective`                     | For objectives | `type`, and what applies of `capturing`, `progress` from 0 to 1, `locked`, `state`, `site`, `carrier`. |
| `attributes`                    | No             | Game-specific detail.                                                                                  |

After any patch, the world must still have every required field. A new entity therefore carries all of its own.

## Delivery

| Kind   | How a reporter sends it                                                                                          | What the agent does                                                            |
|--------|------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------|
| Events | In order, one request at a time. Retried on 429, 5xx and no answer                                               | Drops one it already took, stores the rest for the panel and streams them live |
| World  | One request at a time, apart from the events. What changed since the last world the agent accepted. Never queued | Streams it live, and sends all of it to a viewer who connects                  |

| Status              | Meaning                                                                            |
|---------------------|------------------------------------------------------------------------------------|
| 204                 | Taken.                                                                             |
| 401, 422            | It will never be taken. The reporter drops it.                                     |
| 409                 | Only for `PATCH`: the agent has no world. The reporter sends all of it with `PUT`. |
| 429, 5xx, no answer | Not now. The reporter tries again.                                                 |

## Limits

| Limit                  | Value                                                |
|------------------------|------------------------------------------------------|
| Request body           | 128 KiB                                              |
| Events                 | 6,000 a minute for each server                       |
| World updates          | 600 a minute for each server, and at most 5 a second |
| `type`                 | 64 characters, after the short name if it has one    |
| Names, classes, ids    | 128 characters                                       |
| `chat_message.message` | 512 characters                                       |
| `entities`             | 256                                                  |
| `items`                | 256                                                  |
| `attributes`           | 32 keys, with a string, number or boolean each       |

## Game coverage

What each game can produce, and from where. *Console* is a reader in the agent. This table is a plan, not a statement of
what ships today.

| Game                             | Short name        | Mod platform                    | Console                                             | Plugin adds                                        |
|----------------------------------|-------------------|---------------------------------|-----------------------------------------------------|----------------------------------------------------|
| Team Fortress 2                  | `tf`              | SourceMod                       | Joins, leaves, chat, teams, kills, rounds, captures | Positions, health, classes, objectives, inventory  |
| Counter-Strike: Source           | `cstrike`         | SourceMod                       | Joins, leaves, chat, teams, kills, rounds           | Positions, health, objectives, inventory           |
| Counter-Strike: Global Offensive | `csgo`            | SourceMod                       | Joins, leaves, chat, teams, kills, rounds           | Positions, health, objectives, inventory           |
| Counter-Strike 2                 | `cs2`             | CounterStrikeSharp              | Joins, leaves, chat, teams, kills, rounds           | Positions, health, objectives, inventory           |
| Day of Defeat: Source            | `dod`             | SourceMod                       | Joins, leaves, chat, teams, kills, rounds, captures | Positions, health, classes, objectives, inventory  |
| Left 4 Dead                      | `left4dead`       | SourceMod                       | Joins, leaves, chat                                 | Kills, teams, rounds, positions, health, inventory |
| Left 4 Dead 2                    | `left4dead2`      | SourceMod                       | Joins, leaves, chat                                 | Kills, teams, rounds, positions, health, inventory |
| Counter-Strike                   | `cstrike_goldsrc` | AMX Mod X                       | Joins, leaves, chat, teams, kills, rounds           | Positions, health, objectives, inventory           |
| Day of Defeat                    | `dod_goldsrc`     | AMX Mod X                       | Joins, leaves, chat, teams, kills, rounds           | Positions, health, objectives, inventory           |
| Team Fortress Classic            | `tfc`             | AMX Mod X                       | Joins, leaves, chat, teams, kills                   | Positions, health, classes, inventory              |
| Minecraft                        | `minecraft`       | Paper, Fabric (not planned yet) | Joins, leaves, chat, deaths                         | Kills by item, positions, health, inventory        |
| Valheim                          | `valheim`         | BepInEx                         | Joins, leaves, deaths                               | Chat, some kills, raids, bosses, positions, health |
| Abiotic Factor                   | `abioticfactor`   | None                            | Joins, leaves                                       |                                                    |

## Open questions

- **Short names.** The table uses the Source engine's game folder names where there is one. The GoldSrc names need
  settling.
- **Breaking change.** The current `player_joined`, `player_left` and `chat_message` payloads move to this shape.
- **Retention.** How long the panel keeps events, and which totals it keeps beyond that.
