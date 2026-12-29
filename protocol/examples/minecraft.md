# Minecraft

An open world with no teams, no rounds and no map changes, and with several dimensions at once. It shows how the
protocol looks when most of the optional parts are missing. **No plugin is planned yet**, so this page shows how one
would report.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                                                |
|------------------|------------------------------------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `minecraft`                                                                                                                                    |
| **Mod platform** | Fabric or Paper                                                                                                                                |
| **Player id**    | The player's UUID, lowercase with dashes. On an offline-mode server it is derived from the name, so it identifies the name and not an account. |
| **Entity key**   | Entity UUID. For a player it is the same as the player id.                                                                                     |
| **Coordinates**  | `[x, y, z]` in blocks. **Y is up.** `yaw` is the game's own: 0 faces south (+Z), and 90 faces west (−X).                                       |
| **Teams**        | None. A server that uses scoreboard teams can send their names as team ids.                                                                    |
| **Rounds**       | No. `context.round` is never sent.                                                                                                             |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Here Quentin was
already playing. `produces` lists every event type the reporter can send, and `world` says that it keeps the live world
too.

```json
{
  "type": "reporter_started",
  "id": "4be2d92174b0b049:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-fabric", "version": "1.0.0" },
    "game": "minecraft",
    "produces": [
      "map_started",
      "player_joined",
      "player_spawned",
      "player_inventory",
      "chat_message",
      "minecraft:dimension_changed",
      "kill",
      "minecraft:advancement_earned",
      "player_left",
      "world"
    ],
    "players": [{ "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38", "name": "Quentin" }]
  }
}
```

### `map_started`

The level finished loading. It is sent once per run, because the map never changes.

```json
{
  "type": "map_started",
  "id": "4be2d92174b0b049:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "world" },
  "payload": { "map": "world" }
}
```

### `player_joined`

Ruth joined. The id is known at once, because the game checks the account before letting anyone in.

```json
{
  "type": "player_joined",
  "id": "4be2d92174b0b049:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "world" },
  "payload": { "player": { "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa", "name": "Ruth" } }
}
```

### `player_spawned`

Ruth entered the world. It is sent on joining and after every death.

```json
{
  "type": "player_spawned",
  "id": "4be2d92174b0b049:4",
  "occurred_at": "2026-12-29T18:00:23Z",
  "context": { "map": "world" },
  "payload": {
    "player": {
      "entity": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "class": "minecraft:player",
      "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "name": "Ruth"
    },
    "world": "minecraft:overworld"
  }
}
```

### `player_inventory`

The slots are the game's own names for them. Empty slots are left out. Only a few items are shown here, but a real event
lists everything the player has. It is the **whole** inventory, and replaces the one before.

```json
{
  "type": "player_inventory",
  "id": "4be2d92174b0b049:5",
  "occurred_at": "2026-12-29T18:00:24Z",
  "context": { "map": "world" },
  "payload": {
    "player": { "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa", "name": "Ruth" },
    "items": [
      { "slot": "weapon.offhand", "class": "minecraft:shield" },
      { "slot": "armor.head", "class": "minecraft:diamond_helmet" },
      {
        "slot": "hotbar.0",
        "class": "minecraft:diamond_sword",
        "name": "Excalibur",
        "count": 1,
        "attributes": { "damage": 112 }
      },
      { "slot": "hotbar.1", "class": "minecraft:bow", "count": 1 },
      { "slot": "inventory.4", "class": "minecraft:arrow", "count": 64 }
    ]
  }
}
```

### `chat_message`

#### To everyone

An ordinary chat message. Everyone on the server sees it.

```json
{
  "type": "chat_message",
  "id": "4be2d92174b0b049:6",
  "occurred_at": "2026-12-29T18:00:53Z",
  "context": { "map": "world" },
  "payload": {
    "player": { "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38", "name": "Quentin" },
    "target_type": "all",
    "message": "found a fortress, come to the nether"
  }
}
```

#### To one player

Quentin used `/msg`, so only Ruth saw it. `target_id` is the recipient's player id. The replies made with `/r` are
reported the same way.

```json
{
  "type": "chat_message",
  "id": "4be2d92174b0b049:7",
  "occurred_at": "2026-12-29T18:00:55Z",
  "context": { "map": "world" },
  "payload": {
    "player": { "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38", "name": "Quentin" },
    "target_type": "player",
    "target_id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
    "message": "meet me at the portal",
    "attributes": { "command": "msg" }
  }
}
```

### `minecraft:dimension_changed`

A game-specific event. Ruth went through a portal.

```json
{
  "type": "minecraft:dimension_changed",
  "id": "4be2d92174b0b049:8",
  "occurred_at": "2026-12-29T18:02:13Z",
  "context": { "map": "world" },
  "payload": {
    "player": {
      "entity": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "class": "minecraft:player",
      "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "name": "Ruth"
    },
    "from": "minecraft:overworld",
    "to": "minecraft:the_nether"
  }
}
```

### `kill`

#### A creature kills a player

A zombie hit Quentin bare-handed, so there is no `weapon`. The zombie has a `class` and nothing else, as creatures have
no
name unless someone gave them one.

```json
{
  "type": "kill",
  "id": "4be2d92174b0b049:9",
  "occurred_at": "2026-12-29T18:02:33Z",
  "context": { "map": "world" },
  "payload": {
    "attacker": { "entity": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "class": "minecraft:zombie" },
    "victim": {
      "entity": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38",
      "class": "minecraft:player",
      "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38",
      "name": "Quentin"
    },
    "cause": "minecraft:mob_attack"
  }
}
```

#### A player kills a player

`weapon` is the item id. The name a player gave it on an anvil is shown in the game's death message, so it is an
attribute.

```json
{
  "type": "kill",
  "id": "4be2d92174b0b049:10",
  "occurred_at": "2026-12-29T18:04:08Z",
  "context": { "map": "world" },
  "payload": {
    "attacker": {
      "entity": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "class": "minecraft:player",
      "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "name": "Ruth"
    },
    "victim": {
      "entity": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38",
      "class": "minecraft:player",
      "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38",
      "name": "Quentin"
    },
    "weapon": "minecraft:diamond_sword",
    "cause": "minecraft:player_attack",
    "attributes": { "weapon_name": "Excalibur" }
  }
}
```

#### Killed by the world

Quentin walked off a cliff. There is no `attacker` and no `weapon`, only the `cause`.

```json
{
  "type": "kill",
  "id": "4be2d92174b0b049:11",
  "occurred_at": "2026-12-29T18:04:52Z",
  "context": { "map": "world" },
  "payload": {
    "victim": {
      "entity": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38",
      "class": "minecraft:player",
      "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38",
      "name": "Quentin"
    },
    "cause": "minecraft:fall"
  }
}
```

#### A player kills a boss

The dragon is a creature too, so the biggest moment in the game is a plain `kill`.

```json
{
  "type": "kill",
  "id": "4be2d92174b0b049:12",
  "occurred_at": "2026-12-29T18:44:52Z",
  "context": { "map": "world" },
  "payload": {
    "attacker": {
      "entity": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "class": "minecraft:player",
      "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "name": "Ruth"
    },
    "victim": { "entity": "1b4e28ba-2fa1-41d2-883f-0016d3cca427", "class": "minecraft:ender_dragon" },
    "weapon": "minecraft:bow",
    "cause": "minecraft:arrow"
  }
}
```

### `minecraft:advancement_earned`

A game-specific event. `advancement` is the id, and `name` is the title in the server's language.

```json
{
  "type": "minecraft:advancement_earned",
  "id": "4be2d92174b0b049:13",
  "occurred_at": "2026-12-29T18:44:52Z",
  "context": { "map": "world" },
  "payload": {
    "player": {
      "entity": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "class": "minecraft:player",
      "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa",
      "name": "Ruth"
    },
    "advancement": "minecraft:end/kill_dragon",
    "name": "Free the End"
  }
}
```

### `player_left`

Quentin left.

```json
{
  "type": "player_left",
  "id": "4be2d92174b0b049:14",
  "occurred_at": "2026-12-29T18:49:52Z",
  "context": { "map": "world" },
  "payload": {
    "player": { "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38", "name": "Quentin" },
    "reason": "Disconnected"
  }
}
```

## World

The plugin sends every player, and near them bosses, hostile mobs, tamed animals, vehicles and projectiles, up to the
entity limit. It leaves out dropped items, experience orbs, passive mobs and anything far from every player. `map` is
the level name, and each entity's `world` is its dimension.

### The full world

Sent when the plugin starts and whenever the agent answers a patch with 409. The two players are in different
dimensions, and a zombie is close to one of them. There is no `teams` and no `round`.

`PUT /v1/world`

```json
{
  "map": "world",
  "entities": {
    "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38": {
      "kind": "player",
      "class": "minecraft:player",
      "player": { "id": "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38", "name": "Quentin" },
      "world": "minecraft:overworld",
      "position": [12.5, 70, -88.2],
      "yaw": 0,
      "alive": true,
      "health": 14,
      "max_health": 20,
      "attributes": { "food": 17, "gamemode": "survival" }
    },
    "a94e07b2-516d-4f83-b2c8-0e6b93d471fa": {
      "kind": "player",
      "class": "minecraft:player",
      "player": { "id": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa", "name": "Ruth" },
      "world": "minecraft:the_nether",
      "position": [3.1, 64, -10.7],
      "yaw": 90,
      "alive": true,
      "health": 20,
      "max_health": 20,
      "attributes": { "food": 20, "gamemode": "survival" }
    },
    "7c9e6679-7425-40de-944b-e07fc1f90ae7": {
      "kind": "npc",
      "class": "minecraft:zombie",
      "world": "minecraft:overworld",
      "position": [15, 70, -84.5],
      "yaw": 137,
      "alive": true,
      "health": 20,
      "max_health": 20
    }
  }
}
```

### Players and creatures move

Only what changed. Positions are rounded to a tenth of a block, which is plenty for a map.

`PATCH /v1/world`

```json
{
  "entities": {
    "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38": { "position": [13.9, 70, -90.4], "yaw": -32.5 },
    "7c9e6679-7425-40de-944b-e07fc1f90ae7": { "position": [14.6, 70, -86.1] }
  }
}
```

### An arrow is shot

A new entity, so it carries everything, `world` included.

`PATCH /v1/world`

```json
{
  "entities": {
    "6fa459ea-ee8a-4ca4-894e-db77e160355e": {
      "kind": "projectile",
      "class": "minecraft:arrow",
      "world": "minecraft:overworld",
      "position": [14, 71.5, -89.8]
    }
  }
}
```

### The zombie dies

Both are gone from the world, or no longer interesting. An arrow stuck in a wall is removed too.

`PATCH /v1/world`

```json
{
  "entities": {
    "6fa459ea-ee8a-4ca4-894e-db77e160355e": null,
    "7c9e6679-7425-40de-944b-e07fc1f90ae7": null
  }
}
```

### A player changes dimension

`world` and `position` in one patch. A panel that got them separately would draw the player in the wrong place for a
moment.

`PATCH /v1/world`

```json
{
  "entities": {
    "a94e07b2-516d-4f83-b2c8-0e6b93d471fa": {
      "world": "minecraft:overworld",
      "position": [24.5, 68, -85]
    }
  }
}
```

### A player rides a horse

The horse was too ordinary to send until someone mounted it. `rider` is the key of the player on it.

`PATCH /v1/world`

```json
{
  "entities": {
    "16fd2706-8baf-433b-82eb-8c7fada847da": {
      "kind": "vehicle",
      "class": "minecraft:horse",
      "world": "minecraft:overworld",
      "position": [24.5, 67, -85],
      "attributes": { "rider": "a94e07b2-516d-4f83-b2c8-0e6b93d471fa" }
    }
  }
}
```

### A player leaves

Quentin's entity is removed. So is any creature that was only sent because he was near.

`PATCH /v1/world`

```json
{
  "entities": { "3d2c1f60-8a47-4b19-9e05-c71d5fa20b38": null }
}
```

## Good to know

- Only kills with a player in them are reported. Mob farms kill thousands of creatures that nobody asks about.
- A player who changes dimension keeps their key. Only `world` and `position` change, and they must change in the same
  patch.
- The panel should draw one dimension at a time. Positions in different dimensions have nothing to do with each other.
- `cause` is the game's damage type. It is there when no weapon explains the death.
