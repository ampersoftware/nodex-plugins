# Valheim

A cooperative open-world survival game with creatures, bosses, raids and ships. Players can come from Steam or, with
crossplay, from other platforms.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                                                                        |
|------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `valheim`                                                                                                                                                              |
| **Mod platform** | BepInEx (C#)                                                                                                                                                           |
| **Player id**    | The platform id as the game writes it, such as `Steam_76561198000000008` or `Xbox_2535400000000001`. Never the number in the ZDOID, which changes on every connection. |
| **Entity key**   | ZDOID, the game's own network id, as `<user>:<number>`, such as `3187745512:42`.                                                                                       |
| **Coordinates**  | `[x, y, z]` in metres. **Y is up**, and sea level is at about 30. `yaw` is in degrees, clockwise from +Z (north).                                                      |
| **Teams**        | None. Everyone is on the same side unless they turn on player-versus-player.                                                                                           |
| **Rounds**       | No. `context.round` is never sent.                                                                                                                                     |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Here Olaf was
already playing. `produces` lists every event type the reporter can send, and `world` says that it keeps the live world
too.

```json
{
  "type": "reporter_started",
  "id": "f2086afc1eeeb4ad:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-bepinex", "version": "1.0.0" },
    "game": "valheim",
    "produces": [
      "map_started",
      "player_joined",
      "player_spawned",
      "chat_message",
      "kill",
      "valheim:raid_started",
      "valheim:raid_ended",
      "valheim:boss_defeated",
      "player_left",
      "world"
    ],
    "players": [{ "id": "Steam_76561198000000008", "name": "Olaf" }]
  }
}
```

### `map_started`

The world finished loading. `map` is the world's name. It is sent once per run, because the world never changes.

```json
{
  "type": "map_started",
  "id": "f2086afc1eeeb4ad:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "Midgard" },
  "payload": { "map": "Midgard" }
}
```

### `player_joined`

Sigrid joined from Xbox. Her id has the same form as Olaf's, with another platform in front. The panel stores it as it
is.

```json
{
  "type": "player_joined",
  "id": "f2086afc1eeeb4ad:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "Midgard" },
  "payload": { "player": { "id": "Xbox_2535400000000001", "name": "Sigrid" } }
}
```

### `player_spawned`

Sigrid's character appeared in the world. It is sent on joining and after every death.

```json
{
  "type": "player_spawned",
  "id": "f2086afc1eeeb4ad:4",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "Midgard" },
  "payload": {
    "player": {
      "entity": "2901177334:1",
      "class": "Player",
      "id": "Xbox_2535400000000001",
      "name": "Sigrid"
    }
  }
}
```

### `chat_message`

#### A shout

A shout reaches everyone on the server.

```json
{
  "type": "chat_message",
  "id": "f2086afc1eeeb4ad:5",
  "occurred_at": "2026-12-29T18:01:37Z",
  "context": { "map": "Midgard" },
  "payload": {
    "player": { "id": "Steam_76561198000000008", "name": "Olaf" },
    "target_type": "all",
    "message": "troll at the base!"
  }
}
```

#### Nearby

Normal talk is heard only nearby. That is neither everyone, a team nor one player, so
the game has its own `target_type`.

```json
{
  "type": "chat_message",
  "id": "f2086afc1eeeb4ad:6",
  "occurred_at": "2026-12-29T18:01:42Z",
  "context": { "map": "Midgard" },
  "payload": {
    "player": { "id": "Xbox_2535400000000001", "name": "Sigrid" },
    "target_type": "valheim:nearby",
    "message": "on my way"
  }
}
```

### `kill`

#### A creature kills a player

A troll killed Olaf. Trolls have a `class` and no id. `name` is left out, because it is the same for every troll.

```json
{
  "type": "kill",
  "id": "f2086afc1eeeb4ad:7",
  "occurred_at": "2026-12-29T18:02:02Z",
  "context": { "map": "Midgard" },
  "payload": {
    "attacker": { "entity": "3187745512:42", "class": "Troll" },
    "victim": {
      "entity": "3187745512:1",
      "class": "Player",
      "id": "Steam_76561198000000008",
      "name": "Olaf"
    }
  }
}
```

#### A player kills a creature

Sigrid took revenge. `weapon` is the item's prefab name.

```json
{
  "type": "kill",
  "id": "f2086afc1eeeb4ad:8",
  "occurred_at": "2026-12-29T18:02:37Z",
  "context": { "map": "Midgard" },
  "payload": {
    "attacker": {
      "entity": "2901177334:1",
      "class": "Player",
      "id": "Xbox_2535400000000001",
      "name": "Sigrid"
    },
    "victim": { "entity": "3187745512:42", "class": "Troll" },
    "weapon": "BowFineWood"
  }
}
```

#### Killed by the world

Olaf cut down a tree and stood under it. There is no attacker, and `cause` says what happened.

```json
{
  "type": "kill",
  "id": "f2086afc1eeeb4ad:9",
  "occurred_at": "2026-12-29T18:04:57Z",
  "context": { "map": "Midgard" },
  "payload": {
    "victim": {
      "entity": "3187745512:1",
      "class": "Player",
      "id": "Steam_76561198000000008",
      "name": "Olaf"
    },
    "cause": "Tree"
  }
}
```

### `valheim:raid_started`

A game-specific event. A raid began at someone's base. `raid` is the game's own name for it.

```json
{
  "type": "valheim:raid_started",
  "id": "f2086afc1eeeb4ad:10",
  "occurred_at": "2026-12-29T18:14:57Z",
  "context": { "map": "Midgard" },
  "payload": { "raid": "army_eikthyr", "position": [342, 32, -1201] }
}
```

### `valheim:raid_ended`

The raid ran out of time.

```json
{
  "type": "valheim:raid_ended",
  "id": "f2086afc1eeeb4ad:11",
  "occurred_at": "2026-12-29T18:16:27Z",
  "context": { "map": "Midgard" },
  "payload": { "raid": "army_eikthyr" }
}
```

### `valheim:boss_defeated`

The first time this world defeated a boss, which unlocks things for everyone. The server always knows it, even when it
did not see the kill, so no player is named.

```json
{
  "type": "valheim:boss_defeated",
  "id": "f2086afc1eeeb4ad:12",
  "occurred_at": "2026-12-29T18:41:27Z",
  "context": { "map": "Midgard" },
  "payload": { "boss": "Eikthyr", "key": "defeated_eikthyr" }
}
```

### `player_left`

Sigrid left. The game gives no reason, so there is none.

```json
{
  "type": "player_left",
  "id": "f2086afc1eeeb4ad:13",
  "occurred_at": "2026-12-29T18:48:07Z",
  "context": { "map": "Midgard" },
  "payload": { "player": { "id": "Xbox_2535400000000001", "name": "Sigrid" } }
}
```

## World

The plugin sends players, bosses, creatures near players, ships and carts. It leaves out trees, rocks, building pieces,
dropped items, chests and projectiles, which is nearly everything in a world with hundreds of thousands of objects.

### The full world

Sent when the plugin starts and whenever the agent answers a patch with 409. Two players, a troll and a ship. There are
no teams and no rounds.

`PUT /v1/world`

```json
{
  "map": "Midgard",
  "entities": {
    "3187745512:1": {
      "kind": "player",
      "class": "Player",
      "player": { "id": "Steam_76561198000000008", "name": "Olaf" },
      "position": [338.4, 32.1, -1199.2],
      "yaw": 200,
      "alive": true,
      "health": 61,
      "max_health": 80
    },
    "2901177334:1": {
      "kind": "player",
      "class": "Player",
      "player": { "id": "Xbox_2535400000000001", "name": "Sigrid" },
      "position": [120, 30.5, -980],
      "yaw": 145,
      "alive": true,
      "health": 95,
      "max_health": 95
    },
    "3187745512:42": {
      "kind": "npc",
      "class": "Troll",
      "position": [340.2, 31.8, -1207.5],
      "yaw": 20,
      "alive": true,
      "health": 600,
      "max_health": 600
    },
    "2901177334:88": {
      "kind": "vehicle",
      "class": "Karve",
      "position": [96.3, 30, -1010.8],
      "yaw": 310
    }
  }
}
```

### Players and creatures move

The troll walks up to Olaf and hits him.

`PATCH /v1/world`

```json
{
  "entities": {
    "3187745512:1": { "health": 12 },
    "3187745512:42": { "position": [339.1, 32, -1201.6] }
  }
}
```

### A player dies

Olaf's character is gone until he respawns. The game deletes the old one, so its key is `null`.

`PATCH /v1/world`

```json
{
  "entities": { "3187745512:1": null }
}
```

### He respawns

A new character means a new key. `player.id` is what says it is still Olaf, which is why the panel must never use the
key to recognise a person.

`PATCH /v1/world`

```json
{
  "entities": {
    "3187745512:97": {
      "kind": "player",
      "class": "Player",
      "player": { "id": "Steam_76561198000000008", "name": "Olaf" },
      "position": [15.2, 33, 4.8],
      "yaw": 0,
      "alive": true,
      "health": 25,
      "max_health": 25
    }
  }
}
```

### A boss is summoned

A boss is an ordinary creature with a lot of health. `attributes.boss` lets the panel make it stand out.

`PATCH /v1/world`

```json
{
  "entities": {
    "2901177334:140": {
      "kind": "npc",
      "class": "Eikthyr",
      "name": "Eikthyr",
      "position": [-210, 38.5, 410],
      "alive": true,
      "health": 500,
      "max_health": 500,
      "attributes": { "boss": true }
    }
  }
}
```

### A ship sails, and the boss is defeated

Unrelated changes share one patch.

`PATCH /v1/world`

```json
{
  "entities": {
    "2901177334:88": { "position": [60.7, 30, -1042.2], "yaw": 290 },
    "2901177334:140": null
  }
}
```

## Good to know

- **Kills are the weak spot.** Each creature is simulated by the client of a nearby player, not by the server. A plugin
  on the server alone may miss kills, or not know who made them. Boss defeats, raids, chat and positions do pass through
  the server.
- **No `player_inventory`.** Inventories live in the players' own games, and the server never sees them.
- Creature names are the game's prefab names, such as `Greydwarf` or `gd_king`.
- Players can hide their position from each other on the in-game map. The world still holds it, so a panel should show
  it only to the server's staff.
- Dungeons are placed high above the ground in the same world, so a player inside one has a very large `y`.
