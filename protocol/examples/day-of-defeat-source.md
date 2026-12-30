# Day of Defeat: Source

World War II team shooter about capturing flags, on the Source engine.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                                |
|------------------|--------------------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `dod`                                                                                                                          |
| **Mod platform** | SourceMod, the same plugin as Team Fortress 2                                                                                  |
| **Player id**    | SteamID64, such as `76561198000000001`. Left out for bots and until Steam has validated the player.                            |
| **Entity key**   | Entity reference (index and serial number), as a string, such as `-2145386493`. Never the bare index, which the engine reuses. |
| **Coordinates**  | `[x, y, z]` in Hammer units (about 1.9 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis.                   |
| **Teams**        | `"2"` Allies, `"3"` Axis, `"1"` spectators, `"0"` none                                                                         |
| **Rounds**       | Yes. Numbered from 1 on each map. A round ends when one side holds every flag.                                                 |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Here one player of
each side was already in. `produces` lists every event type the reporter can send, and `world` says that it keeps the
live world too.

```json
{
  "type": "reporter_started",
  "id": "5ac27e8332424e22:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-sourcemod", "version": "1.0.0" },
    "game": "dod",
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
      "round_ended",
      "player_left",
      "map_ended",
      "world"
    ],
    "players": [
      { "id": "76561198000000003", "name": "Ivan", "team": "2" },
      { "id": "76561198000000004", "name": "Judy", "team": "3" }
    ]
  }
}
```

### `map_started`

The server loaded `dod_anzio`.

```json
{
  "type": "map_started",
  "id": "5ac27e8332424e22:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "dod_anzio" },
  "payload": { "map": "dod_anzio" }
}
```

### `player_joined`

Karl connected and his account was validated. He has not picked a side yet.

```json
{
  "type": "player_joined",
  "id": "5ac27e8332424e22:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "dod_anzio" },
  "payload": { "player": { "id": "76561198000000005", "name": "Karl" } }
}
```

### `team_changed`

Karl joined the Allies. He had no side before, so there is no `previous`.

```json
{
  "type": "team_changed",
  "id": "5ac27e8332424e22:4",
  "occurred_at": "2026-12-29T18:00:29Z",
  "context": { "map": "dod_anzio" },
  "payload": { "player": { "id": "76561198000000005", "name": "Karl", "team": "2" }, "team": "2" }
}
```

### `round_started`

The round went live and players can move.

```json
{
  "type": "round_started",
  "id": "5ac27e8332424e22:5",
  "occurred_at": "2026-12-29T18:00:41Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": { "round": 1 }
}
```

### `player_spawned`

Karl spawned as a machine gunner. Players respawn in waves, so several of these arrive at once.

```json
{
  "type": "player_spawned",
  "id": "5ac27e8332424e22:6",
  "occurred_at": "2026-12-29T18:00:41Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2143289334",
      "class": "player",
      "id": "76561198000000005",
      "name": "Karl",
      "team": "2"
    },
    "attributes": { "class": "machinegunner" }
  }
}
```

### `player_inventory`

Karl spawned with what his class carries. It is the **whole** inventory, and replaces the one before.

```json
{
  "type": "player_inventory",
  "id": "5ac27e8332424e22:7",
  "occurred_at": "2026-12-29T18:00:42Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000005", "name": "Karl", "team": "2" },
    "items": [
      { "slot": "primary", "class": "30cal", "attributes": { "clip": 150, "ammo": 150 } },
      { "slot": "secondary", "class": "colt", "attributes": { "clip": 7, "ammo": 14 } },
      { "slot": "melee", "class": "amerknife" }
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
  "id": "5ac27e8332424e22:8",
  "occurred_at": "2026-12-29T18:00:50Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Judy", "team": "3" },
    "target_type": "all",
    "message": "nice shot"
  }
}
```

#### To the team

Written with `say_team`. Only the Allies saw it in the game.

```json
{
  "type": "chat_message",
  "id": "5ac27e8332424e22:9",
  "occurred_at": "2026-12-29T18:00:53Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Ivan", "team": "2" },
    "target_type": "team",
    "target_id": "2",
    "message": "need two on the church"
  }
}
```

#### To one player

Judy used `sm_psay`, SourceMod's private message command, so only Ivan saw it. `target_id` is the recipient's player id.
The game itself has no private messages: they exist only where a plugin adds them, and other plugins may use other
commands.

```json
{
  "type": "chat_message",
  "id": "5ac27e8332424e22:10",
  "occurred_at": "2026-12-29T18:00:55Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Judy", "team": "3" },
    "target_type": "player",
    "target_id": "76561198000000003",
    "message": "please stop spamming the chat",
    "attributes": { "command": "sm_psay" }
  }
}
```

#### An admin to everyone

Judy is an admin and made an announcement with `sm_say`. Everyone could read it, so the target is `all`, as for ordinary
chat. `attributes.command` is what tells the two apart.

```json
{
  "type": "chat_message",
  "id": "5ac27e8332424e22:11",
  "occurred_at": "2026-12-29T18:00:57Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Judy", "team": "3" },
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
  "id": "5ac27e8332424e22:12",
  "occurred_at": "2026-12-29T18:00:59Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "target_type": "all",
    "message": "the server restarts at 21:00",
    "attributes": { "command": "sm_say" }
  }
}
```

#### A player to the admins

Ivan asked the admins for help, by starting a team chat message with `@`. SourceMod shows it only to admins, as
`sm_chat` does, and it must not be reported as team chat too. A panel can treat it as a report from a player.

```json
{
  "type": "chat_message",
  "id": "5ac27e8332424e22:13",
  "occurred_at": "2026-12-29T18:01:01Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Ivan", "team": "2" },
    "target_type": "admins",
    "message": "can someone check the player who just joined?",
    "attributes": { "command": "sm_chat" }
  }
}
```

### `kill`

#### A player kills a player

Ivan shot Judy with his rifle. `weapon` is the name in the game's own kill event.

```json
{
  "type": "kill",
  "id": "5ac27e8332424e22:14",
  "occurred_at": "2026-12-29T18:01:09Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386488",
      "class": "player",
      "id": "76561198000000003",
      "name": "Ivan",
      "team": "2"
    },
    "victim": {
      "entity": "-2144337911",
      "class": "player",
      "id": "76561198000000004",
      "name": "Judy",
      "team": "3"
    },
    "weapon": "garand"
  }
}
```

#### A suicide

Judy blew herself up with her own grenade. The game names her as her own attacker, and the event keeps it that way:
`attacker` and `victim` are the same entity.

```json
{
  "type": "kill",
  "id": "5ac27e8332424e22:15",
  "occurred_at": "2026-12-29T18:01:31Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2144337911",
      "class": "player",
      "id": "76561198000000004",
      "name": "Judy",
      "team": "3"
    },
    "victim": {
      "entity": "-2144337911",
      "class": "player",
      "id": "76561198000000004",
      "name": "Judy",
      "team": "3"
    },
    "weapon": "frag_ger"
  }
}
```

### `objective_captured`

The Allies took the church. `objective` is the flag's key in the world. This point needs two people, so there are two in
`players`.

```json
{
  "type": "objective_captured",
  "id": "5ac27e8332424e22:16",
  "occurred_at": "2026-12-29T18:01:49Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": {
    "objective": "-2140143603",
    "name": "Church",
    "team": "2",
    "players": [
      {
        "entity": "-2145386488",
        "class": "player",
        "id": "76561198000000003",
        "name": "Ivan",
        "team": "2"
      },
      {
        "entity": "-2143289334",
        "class": "player",
        "id": "76561198000000005",
        "name": "Karl",
        "team": "2"
      }
    ]
  }
}
```

### `round_ended`

The Allies hold every flag and win the round. `scores` is how many rounds each team has won after it, by team id.
`reason` is `all_flags_captured`, `bomb_exploded` or `time_limit`, and left out if the game doesn't say.

```json
{
  "type": "round_ended",
  "id": "5ac27e8332424e22:17",
  "occurred_at": "2026-12-29T18:03:24Z",
  "context": { "map": "dod_anzio", "round": 1 },
  "payload": { "round": 1, "winner": "2", "reason": "all_flags_captured", "scores": { "2": 1, "3": 0 } }
}
```

### `player_left`

Judy lost her connection. The text is the game's own.

```json
{
  "type": "player_left",
  "id": "5ac27e8332424e22:18",
  "occurred_at": "2026-12-29T18:03:38Z",
  "context": { "map": "dod_anzio" },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Judy", "team": "3" },
    "reason": "Judy timed out"
  }
}
```

### `map_ended`

The time limit ran out. The next `map_started` follows.

```json
{
  "type": "map_ended",
  "id": "5ac27e8332424e22:19",
  "occurred_at": "2026-12-29T18:18:38Z",
  "context": { "map": "dod_anzio" },
  "payload": { "map": "dod_anzio" }
}
```

## World

The plugin sends players, flags and thrown or fired explosives. It leaves out dropped weapons, ammo boxes and props.

### The full world

Sent when the plugin starts, when the map changes, and whenever the agent answers a patch with 409. It shows one player
of each side and two flags: one the Allies are taking, and one nobody owns.

`PUT /v1/world`

```json
{
  "map": "dod_anzio",
  "teams": {
    "2": { "name": "Allies", "color": "#4c7a4c", "score": 3 },
    "3": { "name": "Axis", "color": "#a83c3c", "score": 2 }
  },
  "round": { "number": 6, "state": "running" },
  "entities": {
    "-2145386488": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000003", "name": "Ivan" },
      "team": "2",
      "position": [-540, 910, 32],
      "yaw": 12,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "class": "rifleman" }
    },
    "-2144337911": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000004", "name": "Judy" },
      "team": "3",
      "position": [220, 1400, 64],
      "yaw": 195,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "class": "sniper" }
    },
    "-2140143603": {
      "kind": "objective",
      "class": "dod_control_point",
      "name": "Church",
      "team": "3",
      "position": [-512, 940, 32],
      "objective": { "type": "control_point", "capturing": "2" }
    },
    "-2140141555": {
      "kind": "objective",
      "class": "dod_control_point",
      "name": "Bridge",
      "position": [1010, 300, 0],
      "objective": { "type": "control_point" }
    }
  }
}
```

### Players move and get hurt

Only what changed: Ivan moved, and Judy was hit.

`PATCH /v1/world`

```json
{
  "entities": { "-2145386488": { "position": [-520, 934, 32] }, "-2144337911": { "health": 20 } }
}
```

### The flag changes hands

The Allies now own the church, and nobody is capturing it, so `capturing` is removed with `null`.

`PATCH /v1/world`

```json
{
  "entities": { "-2140143603": { "team": "2", "objective": { "capturing": null } } }
}
```

### A grenade is thrown

A new entity, so it carries everything needed to draw it.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2097151744": {
      "kind": "projectile",
      "class": "grenade_frag_ger",
      "team": "3",
      "position": [200, 1360, 90]
    }
  }
}
```

### It explodes and kills

The grenade is gone, and Ivan is dead but still on the server, waiting for the next wave.

`PATCH /v1/world`

```json
{
  "entities": { "-2097151744": null, "-2145386488": { "alive": false, "health": 0 } }
}
```

### The round is won

Only the winner's score is in the patch.

`PATCH /v1/world`

```json
{
  "teams": { "2": { "score": 4 } },
  "round": { "state": "ended" }
}
```

### A player leaves

Judy's entity is removed.

`PATCH /v1/world`

```json
{
  "entities": { "-2144337911": null }
}
```

## Good to know

- The flags carry the game's own names, so a panel can label them without knowing the map.
- A flag nobody owns has no `team`.
- How far a capture is, is not known, so there is no `progress`.
