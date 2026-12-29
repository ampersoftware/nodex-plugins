# Team Fortress Classic

The GoldSrc ancestor of Team Fortress 2: classes, sentry guns and, on most maps, two flags to steal.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                       |
|------------------|-----------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `tfc`                                                                                                                 |
| **Mod platform** | AMX Mod X                                                                                                             |
| **Player id**    | SteamID in the engine's own form, such as `STEAM_0:1:1234567`. Left out for bots, and while it is `STEAM_ID_PENDING`. |
| **Entity key**   | Entity index and serial number, joined with a dot, such as `5.12`. The index alone is reused.                         |
| **Coordinates**  | `[x, y, z]` in engine units (about 2.5 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis.          |
| **Teams**        | `"1"` Blue, `"2"` Red, `"3"` Yellow, `"4"` Green, `"0"` none. Most maps use two, some use four.                       |
| **Rounds**       | No. A map is one long game, so there are no round events and `context.round` is never sent.                           |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Here one player of
each team was already in. `produces` lists every event type the reporter can send, and `world` says that it keeps the
live world too.

```json
{
  "type": "reporter_started",
  "id": "07be63f307961733:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-amxmodx", "version": "1.0.0" },
    "game": "tfc",
    "produces": [
      "map_started",
      "player_joined",
      "team_changed",
      "player_spawned",
      "player_inventory",
      "chat_message",
      "kill",
      "tfc:flag_taken",
      "tfc:flag_dropped",
      "objective_captured",
      "player_left",
      "map_ended",
      "world"
    ],
    "players": [
      { "id": "STEAM_0:1:1234567", "name": "Liam", "team": "1" },
      { "id": "STEAM_0:0:7654321", "name": "Mia", "team": "2" }
    ]
  }
}
```

### `map_started`

The server loaded `2fort`.

```json
{
  "type": "map_started",
  "id": "07be63f307961733:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "2fort" },
  "payload": { "map": "2fort" }
}
```

### `player_joined`

Noah connected. No team yet.

```json
{
  "type": "player_joined",
  "id": "07be63f307961733:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "2fort" },
  "payload": { "player": { "id": "STEAM_0:1:2222222", "name": "Noah" } }
}
```

### `team_changed`

Noah moved from Blue to Red.

```json
{
  "type": "team_changed",
  "id": "07be63f307961733:4",
  "occurred_at": "2026-12-29T18:00:34Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:2222222", "name": "Noah", "team": "2" },
    "team": "2",
    "previous": "1"
  }
}
```

### `player_spawned`

Noah spawned as an Engineer.

```json
{
  "type": "player_spawned",
  "id": "07be63f307961733:5",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": {
      "entity": "10.3",
      "class": "player",
      "id": "STEAM_0:1:2222222",
      "name": "Noah",
      "team": "2"
    },
    "attributes": { "class": "engineer" }
  }
}
```

### `player_inventory`

Noah spawned with what an Engineer carries. It is the **whole** inventory, and replaces the one before.

```json
{
  "type": "player_inventory",
  "id": "07be63f307961733:6",
  "occurred_at": "2026-12-29T18:00:38Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:2222222", "name": "Noah", "team": "2" },
    "items": [
      { "slot": "primary", "class": "tf_weapon_supershotgun" },
      { "slot": "secondary", "class": "tf_weapon_railgun" },
      { "slot": "melee", "class": "tf_weapon_spanner" }
    ]
  }
}
```

### `chat_message`

#### To everyone

Written with `say`, so everyone sees it.

```json
{
  "type": "chat_message",
  "id": "07be63f307961733:7",
  "occurred_at": "2026-12-29T18:00:46Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Liam", "team": "1" },
    "target_type": "all",
    "message": "anyone up for a scrim later?"
  }
}
```

#### To the team

Written with `say_team`. Only Red saw it in the game.

```json
{
  "type": "chat_message",
  "id": "07be63f307961733:8",
  "occurred_at": "2026-12-29T18:01:16Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:2222222", "name": "Noah", "team": "2" },
    "target_type": "team",
    "target_id": "2",
    "message": "sg up in the basement"
  }
}
```

#### To one player

Liam used `amx_psay`, AMX Mod X's private message command, so only Noah saw it. `target_id` is the recipient's player
id. The game itself has no private messages: they exist only where a plugin adds them, and other plugins may use other
commands.

```json
{
  "type": "chat_message",
  "id": "07be63f307961733:9",
  "occurred_at": "2026-12-29T18:01:18Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Liam", "team": "1" },
    "target_type": "player",
    "target_id": "STEAM_0:1:2222222",
    "message": "please stop spamming the chat",
    "attributes": { "command": "amx_psay" }
  }
}
```

#### An admin to everyone

Liam is an admin and made an announcement with `amx_say`. Everyone could read it, so the target is `all`, as for
ordinary chat. `attributes.command` is what tells the two apart.

```json
{
  "type": "chat_message",
  "id": "07be63f307961733:10",
  "occurred_at": "2026-12-29T18:01:20Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Liam", "team": "1" },
    "target_type": "all",
    "message": "map vote in two minutes",
    "attributes": { "command": "amx_say" }
  }
}
```

#### The server to everyone

The same command, run from the server console. No player wrote it, so `player` is left out, which means the message is
the server's own.

```json
{
  "type": "chat_message",
  "id": "07be63f307961733:11",
  "occurred_at": "2026-12-29T18:01:22Z",
  "context": { "map": "2fort" },
  "payload": {
    "target_type": "all",
    "message": "the server restarts at 21:00",
    "attributes": { "command": "amx_say" }
  }
}
```

#### A player to the admins

Noah asked the admins for help, by starting a team chat message with `@`. AMX Mod X shows it only to admins, as
`amx_chat` does, and it must not be reported as team chat too. A panel can treat it as a report from a player.

```json
{
  "type": "chat_message",
  "id": "07be63f307961733:12",
  "occurred_at": "2026-12-29T18:01:24Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:1:2222222", "name": "Noah", "team": "2" },
    "target_type": "admins",
    "message": "can someone check the player who just joined?",
    "attributes": { "command": "amx_chat" }
  }
}
```

### `kill`

#### A player kills a player

Mia hit Liam with a rocket.

```json
{
  "type": "kill",
  "id": "07be63f307961733:13",
  "occurred_at": "2026-12-29T18:01:27Z",
  "context": { "map": "2fort" },
  "payload": {
    "attacker": {
      "entity": "7.9",
      "class": "player",
      "id": "STEAM_0:0:7654321",
      "name": "Mia",
      "team": "2"
    },
    "victim": {
      "entity": "4.2",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Liam",
      "team": "1"
    },
    "weapon": "rocket"
  }
}
```

#### A sentry gun kills a player

Noah's sentry gun killed Liam. The game credits its owner, so Noah is the `attacker`.

```json
{
  "type": "kill",
  "id": "07be63f307961733:14",
  "occurred_at": "2026-12-29T18:01:53Z",
  "context": { "map": "2fort" },
  "payload": {
    "attacker": {
      "entity": "10.3",
      "class": "player",
      "id": "STEAM_0:1:2222222",
      "name": "Noah",
      "team": "2"
    },
    "victim": {
      "entity": "4.2",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Liam",
      "team": "1"
    },
    "weapon": "sentrygun"
  }
}
```

### `tfc:flag_taken`

A game-specific event. Liam picked up Red's flag. `flag` is its key in the world.

```json
{
  "type": "tfc:flag_taken",
  "id": "07be63f307961733:15",
  "occurred_at": "2026-12-29T18:02:34Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": {
      "entity": "4.2",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Liam",
      "team": "1"
    },
    "flag": "61.1",
    "team": "2"
  }
}
```

### `tfc:flag_dropped`

He died on the way, and the flag lies where he fell until it returns by itself.

```json
{
  "type": "tfc:flag_dropped",
  "id": "07be63f307961733:16",
  "occurred_at": "2026-12-29T18:02:47Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": {
      "entity": "4.2",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Liam",
      "team": "1"
    },
    "flag": "61.1",
    "team": "2"
  }
}
```

### `objective_captured`

On the next try Liam carried it home. `team` is the team that **scored**, not the one the flag belongs to.

```json
{
  "type": "objective_captured",
  "id": "07be63f307961733:17",
  "occurred_at": "2026-12-29T18:03:45Z",
  "context": { "map": "2fort" },
  "payload": {
    "objective": "61.1",
    "name": "Red flag",
    "team": "1",
    "players": [
      { "entity": "4.2", "class": "player", "id": "STEAM_0:1:1234567", "name": "Liam", "team": "1" }
    ]
  }
}
```

### `player_left`

Mia left.

```json
{
  "type": "player_left",
  "id": "07be63f307961733:18",
  "occurred_at": "2026-12-29T18:04:55Z",
  "context": { "map": "2fort" },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Mia", "team": "2" },
    "reason": "Client left the game"
  }
}
```

### `map_ended`

The time limit ran out.

```json
{
  "type": "map_ended",
  "id": "07be63f307961733:19",
  "occurred_at": "2026-12-29T18:24:55Z",
  "context": { "map": "2fort" },
  "payload": { "map": "2fort" }
}
```

## World

The plugin sends players, sentry guns, dispensers, rockets, grenades and flags. It leaves out backpacks, dropped ammo
and props.

### The full world

Sent when the plugin starts, when the map changes, and whenever the agent answers a patch with 409. There is no `round`,
because the game has none.

`PUT /v1/world`

```json
{
  "map": "2fort",
  "teams": {
    "1": { "name": "Blue", "color": "#4a78b5", "score": 10 },
    "2": { "name": "Red", "color": "#b53d3d", "score": 20 }
  },
  "entities": {
    "4.2": {
      "kind": "player",
      "class": "player",
      "player": { "id": "STEAM_0:1:1234567", "name": "Liam" },
      "team": "1",
      "position": [-300, 1100, 40],
      "yaw": 270,
      "alive": true,
      "health": 90,
      "max_health": 90,
      "attributes": { "class": "scout" }
    },
    "10.3": {
      "kind": "player",
      "class": "player",
      "player": { "id": "STEAM_0:1:2222222", "name": "Noah" },
      "team": "2",
      "position": [-820, -1900, -160],
      "yaw": 95,
      "alive": true,
      "health": 80,
      "max_health": 80,
      "attributes": { "class": "engineer" }
    },
    "143.9": {
      "kind": "building",
      "class": "building_sentrygun",
      "team": "2",
      "position": [-900, -1980, -160],
      "health": 150,
      "attributes": { "level": 1 }
    },
    "61.1": {
      "kind": "objective",
      "class": "item_tfgoal",
      "name": "Red flag",
      "team": "2",
      "position": [-512, -2100, -200],
      "objective": { "type": "flag", "state": "home" }
    }
  }
}
```

### Players move

Only the position that changed.

`PATCH /v1/world`

```json
{
  "entities": { "4.2": { "position": [-280, 960, 40] } }
}
```

### The flag is taken

`carrier` is the key of the entity that holds it. From now on its position follows him, but the panel can also just draw
it on the carrier.

`PATCH /v1/world`

```json
{
  "entities": {
    "61.1": { "position": [-512, -2100, -200], "objective": { "state": "carried", "carrier": "4.2" } },
    "4.2": { "position": [-512, -2100, -200] }
  }
}
```

### The sentry gun is upgraded, and a rocket flies

A changed building sends only what changed. A new rocket sends everything.

`PATCH /v1/world`

```json
{
  "entities": {
    "143.9": { "health": 180, "attributes": { "level": 2 } },
    "150.4": {
      "kind": "projectile",
      "class": "tf_rpg_rocket",
      "team": "2",
      "position": [-700, -1950, -140]
    }
  }
}
```

### The carrier dies

The rocket is gone, Liam is dead, and the flag lies on the ground. `carrier` is `null`, which removes it.

`PATCH /v1/world`

```json
{
  "entities": {
    "150.4": null,
    "4.2": { "alive": false, "health": 0 },
    "61.1": { "position": [-690, -1940, -200], "objective": { "state": "dropped", "carrier": null } }
  }
}
```

### A capture scores

The flag is home again, and Blue has ten more points.

`PATCH /v1/world`

```json
{
  "teams": { "1": { "score": 20 } },
  "entities": { "61.1": { "position": [-512, -2100, -200], "objective": { "state": "home" } } }
}
```

## Good to know

- Flags are generic goal entities in this engine, and each map sets them up its own way. The plugin has to recognise
  them by their model or name.
- A flag being carried keeps its own entity. Its position follows the carrier.
- The same person has a SteamID64 in newer games. Both forms hold the same account number, so the panel can convert one
  into the other. The plugin should not.
- The engine has no HTTP client of its own, so the plugin needs an AMX Mod X module that can send `POST`, `PUT` and
  `PATCH`.
