# Team Fortress 2

Class-based team shooter with the richest world of the games here: nine classes, buildings, visible projectiles and
several kinds of objectives. It is the first game the protocol is built for.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                                |
|------------------|--------------------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `tf`                                                                                                                           |
| **Mod platform** | SourceMod                                                                                                                      |
| **Player id**    | SteamID64, such as `76561198000000001`. Left out for bots and until Steam has validated the player.                            |
| **Entity key**   | Entity reference (index and serial number), as a string, such as `-2145386493`. Never the bare index, which the engine reuses. |
| **Coordinates**  | `[x, y, z]` in Hammer units (about 1.9 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis.                   |
| **Teams**        | `"2"` RED, `"3"` BLU, `"1"` spectators, `"0"` none                                                                             |
| **Rounds**       | Yes. Numbered from 1 on each map. The number goes up after each round win.                                                     |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Here Alice and Bob
were already playing. `produces` lists every event type the reporter can send, and `world` says that it keeps the live
world too.

```json
{
  "type": "reporter_started",
  "id": "3f9c1a6752365bae:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-sourcemod", "version": "1.0.0" },
    "game": "tf",
    "produces": [
      "map_started",
      "player_joined",
      "team_changed",
      "round_started",
      "player_spawned",
      "player_inventory",
      "chat_message",
      "kill",
      "objective_captured",
      "tf:uber_deployed",
      "tf:building_built",
      "tf:building_destroyed",
      "round_ended",
      "player_left",
      "map_ended",
      "tf:mvm_bomb_deployed",
      "tf:mvm_mission_completed",
      "world"
    ],
    "players": [
      { "id": "76561198000000001", "name": "Alice", "team": "2" },
      { "id": "76561198000000002", "name": "Bob", "team": "3" }
    ]
  }
}
```

### `map_started`

The server loaded `cp_badlands`. The map name is the one the server loads it by, not a display name.

```json
{
  "type": "map_started",
  "id": "3f9c1a6752365bae:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "cp_badlands" },
  "payload": { "map": "cp_badlands" }
}
```

### `player_joined`

Carol connected and Steam validated her account. She has not picked a team, so there is none in the event. A map change
does not send it again.

```json
{
  "type": "player_joined",
  "id": "3f9c1a6752365bae:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "cp_badlands" },
  "payload": { "player": { "id": "76561198000000003", "name": "Carol" } }
}
```

### `team_changed`

Carol switched from BLU to RED. `player.team` and `team` are both the new team, `previous` is the one she left.

```json
{
  "type": "team_changed",
  "id": "3f9c1a6752365bae:4",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "cp_badlands" },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Carol", "team": "2" },
    "team": "2",
    "previous": "3"
  }
}
```

### `round_started`

The round went live. The `context` of every event from here on carries its number.

```json
{
  "type": "round_started",
  "id": "3f9c1a6752365bae:5",
  "occurred_at": "2026-12-29T18:00:47Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": { "round": 1 }
}
```

### `player_spawned`

Carol spawned as a Medic. In TF2 players respawn all the time, so this event is among the most frequent. A class change
shows here, on the next spawn.

```json
{
  "type": "player_spawned",
  "id": "3f9c1a6752365bae:6",
  "occurred_at": "2026-12-29T18:00:48Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2142240763",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "2"
    },
    "attributes": { "class": "medic" }
  }
}
```

### `player_inventory`

Carol spawned with her loadout. `class` is the weapon's entity class, which several items share, so `attributes.item`
says which item it is, by its number in the game's item schema. There is no `name`, because a plugin can't read the
schema. It is the **whole** inventory, and replaces the one before.

```json
{
  "type": "player_inventory",
  "id": "3f9c1a6752365bae:7",
  "occurred_at": "2026-12-29T18:00:49Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Carol", "team": "2" },
    "items": [
      {
        "slot": "primary",
        "class": "tf_weapon_crossbow",
        "attributes": { "item": 305 }
      },
      {
        "slot": "secondary",
        "class": "tf_weapon_medigun",
        "attributes": { "item": 29 }
      },
      { "slot": "melee", "class": "tf_weapon_bonesaw", "attributes": { "item": 37 } }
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
  "id": "3f9c1a6752365bae:8",
  "occurred_at": "2026-12-29T18:00:56Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000002", "name": "Bob", "team": "3" },
    "target_type": "all",
    "message": "gg last map"
  }
}
```

#### To the team

Written with `say_team`. Only RED saw it in the game.

```json
{
  "type": "chat_message",
  "id": "3f9c1a6752365bae:9",
  "occurred_at": "2026-12-29T18:01:02Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Carol", "team": "2" },
    "target_type": "team",
    "target_id": "2",
    "message": "uber ready, push mid"
  }
}
```

#### To one player

Bob used `sm_psay`, SourceMod's private message command, so only Carol saw it. `target_id` is the recipient's player id.
The game itself has no private messages: they exist only where a plugin adds them, and other plugins may use other
commands.

```json
{
  "type": "chat_message",
  "id": "3f9c1a6752365bae:10",
  "occurred_at": "2026-12-29T18:01:04Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000002", "name": "Bob", "team": "3" },
    "target_type": "player",
    "target_id": "76561198000000003",
    "message": "please stop spamming the chat",
    "attributes": { "command": "sm_psay" }
  }
}
```

#### An admin to everyone

Bob is an admin and made an announcement with `sm_say`. Everyone could read it, so the target is `all`, as for ordinary
chat. `attributes.command` is what tells the two apart.

```json
{
  "type": "chat_message",
  "id": "3f9c1a6752365bae:11",
  "occurred_at": "2026-12-29T18:01:06Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000002", "name": "Bob", "team": "3" },
    "target_type": "all",
    "message": "map vote in two minutes",
    "attributes": { "command": "sm_say" }
  }
}
```

#### The server to everyone

The same command, run from the server console. No player wrote it, so `player` is left out, which means the message is
the server's own.

```json
{
  "type": "chat_message",
  "id": "3f9c1a6752365bae:12",
  "occurred_at": "2026-12-29T18:01:08Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "target_type": "all",
    "message": "the server restarts at 21:00",
    "attributes": { "command": "sm_say" }
  }
}
```

#### A player to the admins

Carol asked the admins for help, by starting a team chat message with `@`. SourceMod shows it only to admins, as
`sm_chat` does, and it must not be reported as team chat too. A panel can treat it as a report from a player.

```json
{
  "type": "chat_message",
  "id": "3f9c1a6752365bae:13",
  "occurred_at": "2026-12-29T18:01:10Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Carol", "team": "2" },
    "target_type": "admins",
    "message": "can someone check the player who just joined?",
    "attributes": { "command": "sm_chat" }
  }
}
```

### `kill`

#### A player kills a player

Alice killed Bob with a critical rocket while Carol was healing her, so Carol is credited with an assist. `weapon` is
the name the game puts in its own kill event. What only TF2 knows, such as crits, is in `attributes`.

```json
{
  "type": "kill",
  "id": "3f9c1a6752365bae:14",
  "occurred_at": "2026-12-29T18:01:19Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    },
    "victim": {
      "entity": "-2143289340",
      "class": "player",
      "id": "76561198000000002",
      "name": "Bob",
      "team": "3"
    },
    "assisters": [
      {
        "entity": "-2142240763",
        "class": "player",
        "id": "76561198000000003",
        "name": "Carol",
        "team": "2"
      }
    ],
    "weapon": "tf_projectile_rocket",
    "attributes": { "crit": "full" }
  }
}
```

#### A sentry gun kills a player

Bob's level 3 sentry gun killed Alice. Bob is the `attacker`, since the game credits him, and `weapon` says it was the
sentry.

```json
{
  "type": "kill",
  "id": "3f9c1a6752365bae:15",
  "occurred_at": "2026-12-29T18:01:33Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2143289340",
      "class": "player",
      "id": "76561198000000002",
      "name": "Bob",
      "team": "3"
    },
    "victim": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    },
    "weapon": "obj_sentrygun3"
  }
}
```

#### A backstab on a bot

A backstab on a bot. The bot has a name but no `id`, so nothing ties it to an account.

```json
{
  "type": "kill",
  "id": "3f9c1a6752365bae:16",
  "occurred_at": "2026-12-29T18:02:03Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    },
    "victim": {
      "entity": "-2141192186",
      "class": "player",
      "name": "Kaboom!",
      "team": "3",
      "bot": true
    },
    "weapon": "knife",
    "attributes": { "custom": "backstab" }
  }
}
```

#### Killed by the world

Carol fell off the map. With nobody to credit there is no `attacker`.

```json
{
  "type": "kill",
  "id": "3f9c1a6752365bae:17",
  "occurred_at": "2026-12-29T18:02:15Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "victim": {
      "entity": "-2142240763",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "2"
    },
    "weapon": "world"
  }
}
```

### `objective_captured`

RED captured the middle point. `objective` is the entity key of the point, the same one the world uses, so the panel can
light up the right marker. `players` are the ones who stood on it.

```json
{
  "type": "objective_captured",
  "id": "3f9c1a6752365bae:18",
  "occurred_at": "2026-12-29T18:02:40Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "objective": "-2101346304",
    "name": "Badlands Central",
    "team": "2",
    "players": [
      {
        "entity": "-2145386493",
        "class": "player",
        "id": "76561198000000001",
        "name": "Alice",
        "team": "2"
      },
      {
        "entity": "-2142240763",
        "class": "player",
        "id": "76561198000000003",
        "name": "Carol",
        "team": "2"
      }
    ]
  }
}
```

### `tf:uber_deployed`

A game-specific event, so its type carries the game's short name. Carol released her charge on Alice.

```json
{
  "type": "tf:uber_deployed",
  "id": "3f9c1a6752365bae:19",
  "occurred_at": "2026-12-29T18:03:20Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2142240763",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "2"
    },
    "target": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    }
  }
}
```

### `tf:building_built`

Bob finished placing a sentry gun. `building.entity` is the key it has in the world.

```json
{
  "type": "tf:building_built",
  "id": "3f9c1a6752365bae:20",
  "occurred_at": "2026-12-29T18:03:25Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2143289340",
      "class": "player",
      "id": "76561198000000002",
      "name": "Bob",
      "team": "3"
    },
    "building": { "entity": "-2130706020", "class": "obj_sentrygun" }
  }
}
```

### `tf:building_destroyed`

Alice destroyed it. A building is not a player or a creature, so this is not a `kill`.

```json
{
  "type": "tf:building_destroyed",
  "id": "3f9c1a6752365bae:21",
  "occurred_at": "2026-12-29T18:03:58Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    },
    "owner": {
      "entity": "-2143289340",
      "class": "player",
      "id": "76561198000000002",
      "name": "Bob",
      "team": "3"
    },
    "building": { "entity": "-2130706020", "class": "obj_sentrygun" },
    "weapon": "tf_projectile_rocket"
  }
}
```

### `round_ended`

RED holds all five points and wins. `scores` holds the score **after** the round, by team id.

```json
{
  "type": "round_ended",
  "id": "3f9c1a6752365bae:22",
  "occurred_at": "2026-12-29T18:05:08Z",
  "context": { "map": "cp_badlands", "round": 1 },
  "payload": {
    "round": 1,
    "winner": "2",
    "reason": "all_points_captured",
    "scores": { "2": 1, "3": 0 }
  }
}
```

### `player_left`

Bob closed the connection himself. `reason` is the game's own text, passed on untouched. It can be a localization token
such as `#TF_Idle_kicked`.

```json
{
  "type": "player_left",
  "id": "3f9c1a6752365bae:23",
  "occurred_at": "2026-12-29T18:05:28Z",
  "context": { "map": "cp_badlands" },
  "payload": {
    "player": { "id": "76561198000000002", "name": "Bob", "team": "3" },
    "reason": "Disconnect by user."
  }
}
```

### `map_ended`

The map is over. The next `map_started` follows once the server has loaded the new one.

```json
{
  "type": "map_ended",
  "id": "3f9c1a6752365bae:24",
  "occurred_at": "2026-12-29T18:20:28Z",
  "context": { "map": "cp_badlands" },
  "payload": { "map": "cp_badlands" }
}
```

## World

The plugin sends players, sentry guns, dispensers, teleporters, rockets, pipes, stickybombs, control points, flags and
the payload cart. It leaves out dropped weapons, ammo packs, ragdolls, props and every other entity.

### The full world

Sent when the plugin starts, when the map changes, and whenever the agent answers a patch with 409. It holds everything
needed to draw the server from nothing: the map, the teams, the round, two players, a sentry gun, a rocket in flight and
a control point BLU is taking from RED.

`PUT /v1/world`

```json
{
  "map": "cp_badlands",
  "teams": {
    "2": { "name": "RED", "color": "#b8383b", "score": 2 },
    "3": { "name": "BLU", "color": "#5885a2", "score": 1 }
  },
  "round": { "number": 4, "state": "running", "ends_at": "2026-12-29T18:25:00Z" },
  "entities": {
    "-2145386493": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000001", "name": "Alice" },
      "team": "2",
      "position": [120, -870, 64],
      "yaw": 90,
      "alive": true,
      "health": 175,
      "max_health": 200,
      "attributes": { "class": "soldier" }
    },
    "-2143289340": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000002", "name": "Bob" },
      "team": "3",
      "position": [310, -40, 8],
      "yaw": 268.5,
      "alive": true,
      "health": 125,
      "max_health": 125,
      "attributes": { "class": "engineer" }
    },
    "-2130706020": {
      "kind": "building",
      "class": "obj_sentrygun",
      "team": "3",
      "position": [300, 10, 0],
      "yaw": 270,
      "health": 216,
      "max_health": 216,
      "attributes": { "level": 3 }
    },
    "-2119172085": {
      "kind": "projectile",
      "class": "tf_projectile_rocket",
      "team": "2",
      "position": [180, -700, 70],
      "yaw": 78
    },
    "-2101346304": {
      "kind": "objective",
      "class": "team_control_point",
      "name": "Badlands Central",
      "team": "2",
      "position": [0, 0, 32],
      "objective": { "type": "control_point", "capturing": "3", "progress": 0.4, "locked": false }
    }
  }
}
```

### Players move and get hurt

The everyday patch, up to five times a second. Alice walked and lost health. Bob did neither, so he is not in it. Her
name, team and class have not changed either, so they are not repeated.

`PATCH /v1/world`

```json
{
  "entities": { "-2145386493": { "position": [131, -842, 64], "yaw": 84, "health": 90 } }
}
```

### A rocket hits, another is fired

The first rocket exploded, so its key is `null`. The second is new, so it carries everything. It has a new key even if
the engine put it in the same slot, because the entity reference includes a serial number.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2119172085": null,
    "-2119170037": {
      "kind": "projectile",
      "class": "tf_projectile_rocket",
      "team": "2",
      "position": [140, -830, 70],
      "yaw": 84
    }
  }
}
```

### A capture progresses

Only the part of the point that changed. `capturing` and `locked` keep their values, because objects are merged field by
field.

`PATCH /v1/world`

```json
{
  "entities": { "-2101346304": { "objective": { "progress": 0.75 } } }
}
```

### The point changes hands

BLU finished the capture. `capturing` is `null`, which removes the field: nobody is taking the point any more.

`PATCH /v1/world`

```json
{
  "entities": { "-2101346304": { "team": "3", "objective": { "capturing": null, "progress": 0 } } }
}
```

### A player dies

Alice is dead, but still on the server.

`PATCH /v1/world`

```json
{
  "entities": { "-2145386493": { "alive": false, "health": 0 } }
}
```

### The player respawns as another class

She is back at her spawn as a Scout, with a new maximum health. Her key is the same, because it is the same player
entity.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2145386493": {
      "position": [-1900, -2300, 96],
      "yaw": 0,
      "alive": true,
      "health": 125,
      "max_health": 125,
      "attributes": { "class": "scout" }
    }
  }
}
```

### A building is destroyed and the round is won

Several unrelated things can share one patch: whatever changed since the last one the agent accepted.

`PATCH /v1/world`

```json
{
  "teams": { "3": { "score": 2 } },
  "round": { "state": "ended" },
  "entities": { "-2130706020": null }
}
```

### The map changes

A new map is always a new full world, never a patch, so nothing of the old map can be left behind. Here nobody has
spawned yet.

`PUT /v1/world`

```json
{
  "map": "pl_upward",
  "teams": {
    "2": { "name": "RED", "color": "#b8383b", "score": 0 },
    "3": { "name": "BLU", "color": "#5885a2", "score": 0 }
  },
  "round": { "number": 1, "state": "waiting" },
  "entities": {
    "-2099249190": {
      "kind": "objective",
      "class": "func_tracktrain",
      "name": "Payload cart",
      "team": "3",
      "position": [-1450, -2010, 130],
      "yaw": 45,
      "objective": { "type": "payload", "progress": 0 }
    }
  }
}
```

## Mann vs. Machine

In this mode up to six players (sometimes more) defend a base on RED against waves of robots on BLU. The messages are
the ones above. What says that it is this mode, and that someone is a robot, is `mode` and `bot`: **a robot is a player
on BLU with `bot: true` while `mode` is `mvm`**.

|              | In Mann vs. Machine                                                                                                                                  |
|--------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Mode**     | `mode` is `mvm`, in `map_started` and in the world. The plugin reads it from the game's rules, not from the map's name.                              |
| **Robots**   | Player entities with a `name`, `bot: true` and no `id`. `attributes.giant` marks the giant ones.                                                     |
| **Rounds**   | One round is one **attempt** at a wave. `attributes.wave` says which wave, and `attributes.waves` how many there are.                                |
| **Tank**     | Not a player: an `npc` of the class `tank_boss`. Destroying it is a `kill`.                                                                          |
| **Bomb**     | An `objective` with a `carrier`.                                                                                                                     |
| **Not sent** | `player_joined`, `player_left`, `team_changed` and `player_spawned` for robots. Hundreds come and go, and the world and the kills already show them. |

### Events

This is another server, after its own `reporter_started`.

#### The mission loads

`mode` is what tells the panel to expect waves and robots.

```json
{
  "type": "map_started",
  "id": "8d03f7b21c5e946a:2",
  "occurred_at": "2026-12-29T20:00:02Z",
  "context": { "map": "mvm_decoy" },
  "payload": { "map": "mvm_decoy", "mode": "mvm" }
}
```

#### A wave starts

The first attempt at the first of seven waves.

```json
{
  "type": "round_started",
  "id": "8d03f7b21c5e946a:3",
  "occurred_at": "2026-12-29T20:03:10Z",
  "context": { "map": "mvm_decoy", "round": 1 },
  "payload": { "round": 1, "attributes": { "wave": 1, "waves": 7 } }
}
```

#### A player destroys a robot

An ordinary `kill`. `bot` on the victim is what keeps it out of player-versus-player statistics.

```json
{
  "type": "kill",
  "id": "8d03f7b21c5e946a:4",
  "occurred_at": "2026-12-29T20:03:52Z",
  "context": { "map": "mvm_decoy", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    },
    "victim": {
      "entity": "-2139095033",
      "class": "player",
      "name": "Giant Soldier",
      "team": "3",
      "bot": true
    },
    "weapon": "tf_projectile_rocket",
    "attributes": { "victim_giant": true }
  }
}
```

#### A robot kills a player

The same, the other way round.

```json
{
  "type": "kill",
  "id": "8d03f7b21c5e946a:5",
  "occurred_at": "2026-12-29T20:04:05Z",
  "context": { "map": "mvm_decoy", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2138046456",
      "class": "player",
      "name": "Scout",
      "team": "3",
      "bot": true
    },
    "victim": {
      "entity": "-2142240763",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "2"
    },
    "weapon": "scattergun"
  }
}
```

#### A tank is destroyed

The tank is not a player, so it has a `class` and a `team`, and no name. It is not a `bot` either: that word is only for
player entities the game controls. The game does not say which weapon did it, so there is none.

```json
{
  "type": "kill",
  "id": "8d03f7b21c5e946a:6",
  "occurred_at": "2026-12-29T20:05:21Z",
  "context": { "map": "mvm_decoy", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386493",
      "class": "player",
      "id": "76561198000000001",
      "name": "Alice",
      "team": "2"
    },
    "victim": { "entity": "-2125463482", "class": "tank_boss", "team": "3" }
  }
}
```

#### The robots deliver the bomb

A game-specific event. `player` is the robot that carried it in.

```json
{
  "type": "tf:mvm_bomb_deployed",
  "id": "8d03f7b21c5e946a:7",
  "occurred_at": "2026-12-29T20:06:00Z",
  "context": { "map": "mvm_decoy", "round": 1 },
  "payload": {
    "player": { "entity": "-2138046456", "class": "player", "name": "Scout", "team": "3", "bot": true }
  }
}
```

#### The wave is lost

BLU wins the round. There are no `scores`, because this mode keeps none.

```json
{
  "type": "round_ended",
  "id": "8d03f7b21c5e946a:8",
  "occurred_at": "2026-12-29T20:06:00Z",
  "context": { "map": "mvm_decoy", "round": 1 },
  "payload": {
    "round": 1,
    "winner": "3",
    "reason": "bomb_deployed",
    "attributes": { "wave": 1, "waves": 7 }
  }
}
```

#### The same wave again

`round` goes up and `wave` does not. That is how the panel sees that it took more than one attempt.

```json
{
  "type": "round_started",
  "id": "8d03f7b21c5e946a:9",
  "occurred_at": "2026-12-29T20:07:30Z",
  "context": { "map": "mvm_decoy", "round": 2 },
  "payload": { "round": 2, "attributes": { "wave": 1, "waves": 7 } }
}
```

#### The wave is won

RED destroyed every robot. The next `round_started` will be round 3 with wave 2.

```json
{
  "type": "round_ended",
  "id": "8d03f7b21c5e946a:10",
  "occurred_at": "2026-12-29T20:12:44Z",
  "context": { "map": "mvm_decoy", "round": 2 },
  "payload": {
    "round": 2,
    "winner": "2",
    "reason": "wave_completed",
    "attributes": { "wave": 1, "waves": 7 }
  }
}
```

#### The mission is won

A game-specific event, sent after the last wave. `mission` is the name of the mission, since one map can have several.
No round is being played, so the `context` has none.

```json
{
  "type": "tf:mvm_mission_completed",
  "id": "8d03f7b21c5e946a:11",
  "occurred_at": "2026-12-29T20:58:20Z",
  "context": { "map": "mvm_decoy" },
  "payload": { "mission": "mvm_decoy_intermediate" }
}
```

### World

#### The full world

A player, a giant robot, a common robot carrying the bomb, and a tank. The tank's health is far above any player's.

`PUT /v1/world`

```json
{
  "map": "mvm_decoy",
  "mode": "mvm",
  "teams": { "2": { "name": "RED", "color": "#b8383b" }, "3": { "name": "BLU", "color": "#5885a2" } },
  "round": { "number": 1, "state": "running", "attributes": { "wave": 1, "waves": 7 } },
  "entities": {
    "-2145386493": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000001", "name": "Alice" },
      "team": "2",
      "position": [210, -640, 128],
      "yaw": 95,
      "alive": true,
      "health": 200,
      "max_health": 200,
      "attributes": { "class": "soldier" }
    },
    "-2139095033": {
      "kind": "player",
      "class": "player",
      "player": { "name": "Giant Soldier" },
      "bot": true,
      "team": "3",
      "position": [180, 1420, 96],
      "yaw": 270,
      "alive": true,
      "health": 3800,
      "max_health": 3800,
      "attributes": { "class": "soldier", "giant": true }
    },
    "-2138046456": {
      "kind": "player",
      "class": "player",
      "player": { "name": "Scout" },
      "bot": true,
      "team": "3",
      "position": [240, 1300, 96],
      "yaw": 268,
      "alive": true,
      "health": 125,
      "max_health": 125,
      "attributes": { "class": "scout" }
    },
    "-2125463482": {
      "kind": "npc",
      "class": "tank_boss",
      "team": "3",
      "position": [-300, 1800, 64],
      "yaw": 270,
      "alive": true,
      "health": 15000,
      "max_health": 15000
    },
    "-2100297727": {
      "kind": "objective",
      "class": "item_teamflag",
      "name": "Bomb",
      "team": "3",
      "position": [240, 1300, 96],
      "objective": { "type": "bomb", "state": "carried", "carrier": "-2138046456" }
    }
  }
}
```

#### The attack goes on

The tank and the giant lose health. The bomb moves with its carrier.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2125463482": { "position": [-300, 1770, 64], "health": 13250 },
    "-2139095033": { "health": 2140 },
    "-2138046456": { "position": [236, 1190, 96] },
    "-2100297727": { "position": [236, 1190, 96] }
  }
}
```

#### The carrier is destroyed

The robot is removed at once, because it will not respawn. The bomb lies where it fell.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2138046456": null,
    "-2100297727": { "objective": { "state": "dropped", "carrier": null } }
  }
}
```

#### Between two waves

The remaining robots are gone, and the bomb with them. `setup` means that the players are getting ready, and the wave is
already the next one.

`PATCH /v1/world`

```json
{
  "round": { "number": 2, "state": "setup", "attributes": { "wave": 2 } },
  "entities": { "-2139095033": null, "-2125463482": null, "-2100297727": null }
}
```

## Good to know

- `attributes.class` is the player class. It is unrelated to the entity's own `class`, which is `player` for every
  player.
- A Spy's disguise must never reach the world as if it were real: `team` and `attributes.class` are the true ones.
- Rockets fly 1,100 units a second, so at five updates a second they move about 220 units between two patches. The panel
  should interpolate.
- Overheal makes `health` larger than `max_health`. That is not an error.
- [Mann vs. Machine](#mann-vs-machine) has a section of its own. Every other mode leaves `mode` out.
