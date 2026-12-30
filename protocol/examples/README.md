# Examples

Example messages for every game Nodex supports: each event a reporter sends, and how the live world is built and
updated.
Read this page first. It explains what is the same everywhere, and the game pages show the rest.

> **Status: draft.** The [protocol](../README.md) defines the format, and these pages show it at work. The ids,
> positions
> and numbers are made up. Class, weapon and other in-game names are written from knowledge of each game and must be
> confirmed on a running server when its plugin is built.

## Games

| Game                                                                   | Short name        | Mod platform                     | Events                    | World |
|------------------------------------------------------------------------|-------------------|----------------------------------|---------------------------|-------|
| [Team Fortress 2](team-fortress-2.md)                                  | `tf`              | SourceMod                        | Yes                       | Yes   |
| [Counter-Strike: Source](counter-strike-source.md)                     | `cstrike`         | SourceMod                        | Yes                       | Yes   |
| [Counter-Strike: Global Offensive](counter-strike-global-offensive.md) | `csgo`            | SourceMod                        | Yes                       | Yes   |
| [Counter-Strike 2](counter-strike-2.md)                                | `cs2`             | CounterStrikeSharp               | Yes                       | Yes   |
| [Counter-Strike](counter-strike.md)                                    | `cstrike_goldsrc` | AMX Mod X                        | Yes                       | Yes   |
| [Day of Defeat: Source](day-of-defeat-source.md)                       | `dod`             | SourceMod                        | Yes                       | Yes   |
| [Day of Defeat](day-of-defeat.md)                                      | `dod_goldsrc`     | AMX Mod X                        | Yes                       | Yes   |
| [Left 4 Dead](left-4-dead.md)                                          | `left4dead`       | SourceMod                        | Yes                       | Yes   |
| [Left 4 Dead 2](left-4-dead-2.md)                                      | `left4dead2`      | SourceMod                        | Yes                       | Yes   |
| [Team Fortress Classic](team-fortress-classic.md)                      | `tfc`             | AMX Mod X                        | Yes                       | Yes   |
| [Minecraft](minecraft.md)                                              | `minecraft`       | Fabric or Paper, not planned yet | Yes                       | Yes   |
| [Valheim](valheim.md)                                                  | `valheim`         | BepInEx                          | Most, kills may be missed | Yes   |
| [Abiotic Factor](abiotic-factor.md)                                    | `abioticfactor`   | None                             | Joins and leaves          | No    |

## Events

An event is something that happened. It is sent once, when it happens, as the body of `POST /v1/events`:

```json
{
  "type": "kill",
  "id": "3f9c1a6752365bae:12",
  "occurred_at": "2026-12-29T18:04:11Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": { }
}
```

| Field         | Meaning                                                                                                                                                                                                                                             |
|---------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `type`        | What happened. A type every game can share has a plain name. One only a single game has starts with the game's short name, such as `tf:uber_deployed`.                                                                                              |
| `id`          | `<run>:<sequence>`. The run is 16 random hexadecimal characters, new each time the reporter starts, and the sequence counts up from 1. A retry keeps the id, so the agent can drop an event it already took. It is the only id a reporter makes up. |
| `occurred_at` | When it happened, in UTC. A retry keeps the time. Whole seconds are enough.                                                                                                                                                                         |
| `context`     | The map and, in games that have them, the round.                                                                                                                                                                                                    |
| `payload`     | What the type needs, as below.                                                                                                                                                                                                                      |

### Context

The reporter fills in `context` when the event **happens**, not when it is sent. An event can wait through retries, and
by then the map or the round may be another.

- **`map`** is there from `map_started` to `map_ended`, both included.
- **`round`** is there from `round_started` to `round_ended`, both included. An event without it did not happen during a
  round, such as a kill after the round was decided, or happened in a game that has no rounds.
- **`reporter_started`** has no `context`. It is about the reporter, not about the game.

A reporter that can't be sure of the round's number, such as after it was reloaded in the middle of a map, leaves
`round` out until the next map. It also sends no `round_started` or `round_ended` until then. A missing round is better
than two rounds mixed under one number.

### Shared types

The agent validates the payload of these, and refuses any other type that does not start with a game's short name.

| Type                 | Sent when                                     | Payload                                                                         |
|----------------------|-----------------------------------------------|---------------------------------------------------------------------------------|
| `reporter_started`   | A reporter started                            | `reporter`, `game`, `produces`, `players` already connected                     |
| `map_started`        | The server loaded a map                       | `map`, `mode` if the game has modes                                             |
| `map_ended`          | The server is leaving a map                   | `map`                                                                           |
| `round_started`      | A round went live                             | `round`, `attributes`                                                           |
| `round_ended`        | A round was decided                           | `round`, `winner`, `reason`, `scores` after the round, `attributes`             |
| `player_joined`      | A player connected. Not again on a map change | `player`                                                                        |
| `player_left`        | A player disconnected                         | `player`, `reason` in the game's own words                                      |
| `team_changed`       | A player changed team                         | `player`, `team`, `previous`                                                    |
| `player_spawned`     | A player entered the game world alive         | `player`, `attributes`                                                          |
| `player_inventory`   | What a player holds changed                   | `player`, `items`                                                               |
| `chat_message`       | Someone wrote in the chat                     | `player`, `target_type`, `target_id`, `message`, `attributes`                   |
| `kill`               | A player killed or was killed                 | `victim`, and if known `attacker`, `assisters`, `weapon`, `cause`, `attributes` |
| `objective_captured` | A team captured something                     | `objective`, `name`, `team`, `players`                                          |

A field that is unknown or does not apply is **left out**. It is never empty, zero or a made-up value.

### Who took part

Everyone in an event is described the same way, person or not:

```json
{ "entity": "-2145386493", "class": "player", "id": "76561198000000001", "name": "Alice", "team": "2" }
{ "entity": "-2141192186", "class": "player", "name": "Kaboom!", "team": "3", "bot": true }
{ "entity": "-2127560690", "class": "witch" }
```

These are a person, a bot and a creature.

| Field    | Meaning                                                                                                                                                                                                                   |
|----------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `entity` | The key it has in the [world](#world), which links the event to its marker on the map. Left out where the body doesn't matter, such as in chat.                                                                           |
| `class`  | The game's own name for what it is.                                                                                                                                                                                       |
| `id`     | The player's persistent account id, in the game's own format. Only for people. **No `id` means it is not a known account.** That can be a bot, or a person the platform has not validated yet, so `bot` tells them apart. |
| `name`   | The name shown in the game.                                                                                                                                                                                               |
| `team`   | The game's own team id.                                                                                                                                                                                                   |
| `bot`    | `true` for a player the game controls. Left out for people and for creatures.                                                                                                                                             |

### Who a message is for

A `chat_message` says who wrote it in `player`, and who could read it in `target_type` and `target_id`:

| `target_type`                          | `target_id`                                                          | Who could read it                                     |
|----------------------------------------|----------------------------------------------------------------------|-------------------------------------------------------|
| `all`                                  | Left out                                                             | Everyone on the server                                |
| `team`                                 | The team id                                                          | That team. Usually the sender's own                   |
| `admins`                               | Left out                                                             | The server's admins. Who they are is up to the server |
| `player`                               | The recipient's player id. Left out if they have none, such as a bot | Only that player                                      |
| A game's own, such as `valheim:nearby` | Left out, unless the game page says otherwise                        | What the game page says                               |

Without a `player`, the server itself wrote the message, such as an announcement from its console.

A message written with a command, and not in the ordinary chat, names the command in `attributes.command`, such as
`sm_say`. An admin's announcement is therefore a message to `all` with a command.

Messages between two players are not public in the game. A reporter sends them unless the server's owner turned that
off, and a panel should show them only to staff who may read them. Announcements and messages to the admins are always
sent.

### What a reporter can send

`produces` in `reporter_started` lists every event type the reporter can send, and `world` if it keeps the live
[world](#world). With it:

- a panel knows what to offer, such as no live map for a server without `world`;
- no event is counted twice when a server has two reporters, such as a plugin and the agent's console reader. For as
  long
  as the plugin runs, the types it produces are taken only from it.

It says what **can** come, not what will. A type that is not listed may be ignored.

### What a player holds

`player_inventory` carries the whole inventory each time, so the newest one replaces the one before. A reporter sends it
after a spawn and when something changed, but **at most once every 10 seconds for each player**. Changes in between are
part of the next one. Ammunition alone is not a change.

| Field of an item | Meaning                                                                                                    |
|------------------|------------------------------------------------------------------------------------------------------------|
| `slot`           | Where it is, by the game's own name or the obvious one, such as `primary`. Several items can share a slot. |
| `class`          | The game's own name for the item.                                                                          |
| `name`           | The name shown in the game, if the class does not say enough.                                              |
| `count`          | How many, where items stack. Left out means one.                                                           |
| `attributes`     | Anything only this game has, such as `clip`.                                                               |

An empty slot is left out. A player with nothing has an empty `items`. It is an event and not part of the world, so it
is
kept and can still be shown after the player left.

### Rules for ids

- **They come from the game.** Nothing is added in front or converted.
- **They are always strings**, even when they are numbers. Many are too large for a JavaScript number.
- **They are only compared, never taken apart.** What is inside differs per game.
- **An account id must outlast the connection.** A client slot or connection number is not one.
- **An entity key says which thing, not which person.** It can change when a player respawns, and it means nothing after
  the entity is gone.
- **An account id is only unique within its game**, so store it together with the game.

## World

The world is what is true right now: who and what is on the map, and where. It is only for the live view. The agent
keeps the latest one in memory and never stores its history.

### `PUT /v1/world`: all of it

Replaces the whole world. A plugin sends it:

- when it starts;
- when the map changes;
- when the agent answers a patch with **409**, which means the agent has no world to apply it to, for example because it
  restarted.

### `PATCH /v1/world`: what changed

Sent up to five times a second, and only when something changed. It is merged into the current world:

| In the patch                    | Effect                                   |
|---------------------------------|------------------------------------------|
| A field with a value            | Replaces that value                      |
| An object, such as `attributes` | Merged field by field, by the same rules |
| An array, such as `position`    | Replaced as a whole                      |
| `null`                          | Removes the field or the entity          |
| Anything not mentioned          | Stays as it was                          |

This is [JSON Merge Patch](https://www.rfc-editor.org/rfc/rfc7396). Values are absolute (`"health": 90`, never
"minus 85"), so applying a patch twice does no harm.

One request is in flight at a time. The plugin compares the game with the last world the agent **accepted**, so if a
patch fails, the next one already contains what it said. Nothing is queued, and nothing old is ever sent.

### What it holds

| Field      | Meaning                                                                                                                                                                                                                      |
|------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `map`      | The map or world, by the name the server loads it by.                                                                                                                                                                        |
| `mode`     | How the game is played, by the game's own name, such as `mvm` or `versus`. Left out in games without modes.                                                                                                                  |
| `teams`    | By team id: `name`, `color`, `score`. Left out in games without teams.                                                                                                                                                       |
| `round`    | `number`, `state` and, if there is a clock, `ends_at`. It is a point in time, so the clock runs down without patches. `state` is `waiting`, `setup`, `running`, `overtime`, `ended` or a game's own, such as `bomb_planted`. |
| `entities` | By entity key, the things worth drawing.                                                                                                                                                                                     |

### An entity

| Field                           | Meaning                                                                                                                       |
|---------------------------------|-------------------------------------------------------------------------------------------------------------------------------|
| `kind`                          | What it is to the panel, the same in every game: `player`, `npc`, `building`, `projectile`, `vehicle`, `objective` or `item`. |
| `class`                         | What it is to the game, such as `obj_sentrygun`. The panel can pick an icon by it, and falls back to the `kind`.              |
| `player`                        | For a player: `name` and, for a person, `id`.                                                                                 |
| `bot`                           | `true` for a player the game controls.                                                                                        |
| `name`, `team`                  | If it has them.                                                                                                               |
| `world`                         | The dimension, in games that have several at once.                                                                            |
| `position`, `yaw`               | Where it is and faces, in the game's own units and axes. Each game page says which.                                           |
| `alive`, `health`, `max_health` | For anything that can die. A dead player who is still connected has `alive: false`.                                           |
| `objective`                     | For objectives: `type`, and what applies of `capturing`, `progress`, `locked`, `state`, `site`, `carrier`.                    |
| `attributes`                    | Anything only this game has.                                                                                                  |

An entity carries all of it when it first appears, in a `PUT` or a `PATCH`. After that, only what changes.

### What is left out

A plugin sends what someone watching the server cares about, not every entity the engine has. Each game page lists its
choice. When there is still too much, players come first, then objectives, buildings and vehicles, then projectiles,
then creatures.

## Answers

| Status             | Meaning                | What the plugin does                                                                 |
|--------------------|------------------------|--------------------------------------------------------------------------------------|
| 204                | Taken                  | Goes on                                                                              |
| 401, 422           | It will never be taken | Drops it and logs an error                                                           |
| 409 (`PATCH` only) | The agent has no world | Sends the full world with `PUT`                                                      |
| 429, 5xx, none     | Not now                | Retries an event with the same `id`. For the world, sends the newest changes instead |
