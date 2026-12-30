# Day of Defeat

The original Day of Defeat (1.3), on the GoldSrc engine.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                       |
|------------------|-----------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `dod_goldsrc`                                                                                                         |
| **Mod platform** | AMX Mod X                                                                                                             |
| **Player id**    | SteamID in the engine's own form, such as `STEAM_0:1:1234567`. Left out for bots, and while it is `STEAM_ID_PENDING`. |
| **Entity key**   | Entity index and serial number, joined with a dot, such as `5.12`. The index alone is reused.                         |
| **Coordinates**  | `[x, y, z]` in engine units (about 2.5 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis.          |
| **Teams**        | `"1"` Allies, `"2"` Axis, `"3"` spectators, `"0"` none. **Not** the numbers Day of Defeat: Source uses.               |
| **Rounds**       | Yes. Numbered from 1 on each map. Players keep playing after a win, and the flags reset.                              |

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
  "id": "d83b46a18d065bd5:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-amxmodx", "version": "1.0.0" },
    "game": "dod_goldsrc",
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
      { "id": "STEAM_0:1:1234567", "name": "Ivan", "team": "1" },
      { "id": "STEAM_0:0:7654321", "name": "Judy", "team": "2" }
    ]
  }
}
```

### `map_started`

The server loaded `dod_avalanche`.

```json
{
  "type": "map_started",
  "id": "d83b46a18d065bd5:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "dod_avalanche" },
  "payload": { "map": "dod_avalanche" }
}
```

### `player_joined`

Karl connected and his account was validated. He has not picked a side yet.

```json
{
  "type": "player_joined",
  "id": "d83b46a18d065bd5:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "dod_avalanche" },
  "payload": { "player": { "id": "STEAM_0:1:2222222", "name": "Karl" } }
}
```

### `team_changed`

Karl joined the Allies. He had no side before, so there is no `previous`.

```json
{
  "type": "team_changed",
  "id": "d83b46a18d065bd5:4",
  "occurred_at": "2026-12-29T18:00:29Z",
  "context": { "map": "dod_avalanche" },
  "payload": { "player": { "id": "STEAM_0:1:2222222", "name": "Karl", "team": "1" }, "team": "1" }
}
```

### `round_started`

The round went live and players can move.

```json
{
  "type": "round_started",
  "id": "d83b46a18d065bd5:5",
  "occurred_at": "2026-12-29T18:00:41Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": { "round": 1 }
}
```

### `player_spawned`

Karl spawned as a machine gunner. Players respawn in waves, so several of these arrive at once.

```json
{
  "type": "player_spawned",
  "id": "d83b46a18d065bd5:6",
  "occurred_at": "2026-12-29T18:00:41Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": {
      "entity": "8.4",
      "class": "player",
      "id": "STEAM_0:1:2222222",
      "name": "Karl",
      "team": "1"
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
  "id": "d83b46a18d065bd5:7",
  "occurred_at": "2026-12-29T18:00:42Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:2222222", "name": "Karl", "team": "1" },
    "items": [
      { "slot": "primary", "class": "mg", "attributes": { "clip": 250 } },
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
  "id": "d83b46a18d065bd5:8",
  "occurred_at": "2026-12-29T18:00:50Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Judy", "team": "2" },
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
  "id": "d83b46a18d065bd5:9",
  "occurred_at": "2026-12-29T18:00:53Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Ivan", "team": "1" },
    "target_type": "team",
    "target_id": "1",
    "message": "need two on the church"
  }
}
```

#### To one player

Judy used `amx_psay`, AMX Mod X's private message command, so only Ivan saw it. `target_id` is the recipient's player
id. The game itself has no private messages: they exist only where a plugin adds them, and other plugins may use other
commands.

```json
{
  "type": "chat_message",
  "id": "d83b46a18d065bd5:10",
  "occurred_at": "2026-12-29T18:00:55Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Judy", "team": "2" },
    "target_type": "player",
    "target_id": "STEAM_0:1:1234567",
    "message": "please stop spamming the chat",
    "attributes": { "command": "amx_psay" }
  }
}
```

#### An admin to everyone

Judy is an admin and made an announcement with `amx_say`. Everyone could read it, so the target is `all`, as for
ordinary chat. `attributes.command` is what tells the two apart.

```json
{
  "type": "chat_message",
  "id": "d83b46a18d065bd5:11",
  "occurred_at": "2026-12-29T18:00:57Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Judy", "team": "2" },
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
  "id": "d83b46a18d065bd5:12",
  "occurred_at": "2026-12-29T18:00:59Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "target_type": "all",
    "message": "the server restarts at 21:00",
    "attributes": { "command": "amx_say" }
  }
}
```

#### A player to the admins

Ivan asked the admins for help, by starting a team chat message with `@`. AMX Mod X shows it only to admins, as
`amx_chat` does, and it must not be reported as team chat too. A panel can treat it as a report from a player.

```json
{
  "type": "chat_message",
  "id": "d83b46a18d065bd5:13",
  "occurred_at": "2026-12-29T18:01:01Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Ivan", "team": "1" },
    "target_type": "admins",
    "message": "can someone check the player who just joined?",
    "attributes": { "command": "amx_chat" }
  }
}
```

### `kill`

#### A player kills a player

Ivan shot Judy with his rifle. `weapon` is the name the game logs.

```json
{
  "type": "kill",
  "id": "d83b46a18d065bd5:14",
  "occurred_at": "2026-12-29T18:01:09Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "3.7",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Ivan",
      "team": "1"
    },
    "victim": {
      "entity": "6.2",
      "class": "player",
      "id": "STEAM_0:0:7654321",
      "name": "Judy",
      "team": "2"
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
  "id": "d83b46a18d065bd5:15",
  "occurred_at": "2026-12-29T18:01:31Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "6.2",
      "class": "player",
      "id": "STEAM_0:0:7654321",
      "name": "Judy",
      "team": "2"
    },
    "victim": {
      "entity": "6.2",
      "class": "player",
      "id": "STEAM_0:0:7654321",
      "name": "Judy",
      "team": "2"
    },
    "weapon": "grenade2"
  }
}
```

### `objective_captured`

The Allies took the church. `objective` is the flag's key in the world. This point needs two people, so there are two in
`players`.

```json
{
  "type": "objective_captured",
  "id": "d83b46a18d065bd5:16",
  "occurred_at": "2026-12-29T18:01:49Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "objective": "78.1",
    "name": "Church",
    "team": "1",
    "players": [
      { "entity": "3.7", "class": "player", "id": "STEAM_0:1:1234567", "name": "Ivan", "team": "1" },
      { "entity": "8.4", "class": "player", "id": "STEAM_0:1:2222222", "name": "Karl", "team": "1" }
    ]
  }
}
```

### `round_ended`

The Allies hold every flag and win the round. `scores` is the score after it, by team id.

```json
{
  "type": "round_ended",
  "id": "d83b46a18d065bd5:17",
  "occurred_at": "2026-12-29T18:03:24Z",
  "context": { "map": "dod_avalanche", "round": 1 },
  "payload": {
    "round": 1,
    "winner": "1",
    "reason": "all_flags_captured",
    "scores": { "1": 25, "2": 0 }
  }
}
```

### `player_left`

Judy lost her connection. The text is the game's own.

```json
{
  "type": "player_left",
  "id": "d83b46a18d065bd5:18",
  "occurred_at": "2026-12-29T18:03:38Z",
  "context": { "map": "dod_avalanche" },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Judy", "team": "2" },
    "reason": "Timed out"
  }
}
```

### `map_ended`

The time limit ran out. The next `map_started` follows.

```json
{
  "type": "map_ended",
  "id": "d83b46a18d065bd5:19",
  "occurred_at": "2026-12-29T18:18:38Z",
  "context": { "map": "dod_avalanche" },
  "payload": { "map": "dod_avalanche" }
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
  "map": "dod_avalanche",
  "teams": {
    "1": { "name": "Allies", "color": "#4c7a4c", "score": 3 },
    "2": { "name": "Axis", "color": "#a83c3c", "score": 2 }
  },
  "round": { "number": 6, "state": "running" },
  "entities": {
    "3.7": {
      "kind": "player",
      "class": "player",
      "player": { "id": "STEAM_0:1:1234567", "name": "Ivan" },
      "team": "1",
      "position": [-540, 910, 32],
      "yaw": 12,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "class": "rifleman" }
    },
    "6.2": {
      "kind": "player",
      "class": "player",
      "player": { "id": "STEAM_0:0:7654321", "name": "Judy" },
      "team": "2",
      "position": [220, 1400, 64],
      "yaw": 195,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "class": "sniper" }
    },
    "78.1": {
      "kind": "objective",
      "class": "dod_control_point",
      "name": "Church",
      "team": "2",
      "position": [-512, 940, 32],
      "objective": { "type": "control_point", "capturing": "1", "progress": 0.5 }
    },
    "79.1": {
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
  "entities": { "3.7": { "position": [-520, 934, 32] }, "6.2": { "health": 20 } }
}
```

### The flag changes hands

The Allies now own the church, and nobody is capturing it, so `capturing` and `progress` are removed with `null`.

`PATCH /v1/world`

```json
{
  "entities": { "78.1": { "team": "1", "objective": { "capturing": null, "progress": null } } }
}
```

### A grenade is thrown

A new entity, so it carries everything needed to draw it.

`PATCH /v1/world`

```json
{
  "entities": {
    "131.5": { "kind": "projectile", "class": "grenade", "team": "2", "position": [200, 1360, 90] }
  }
}
```

### It explodes and kills

The grenade is gone, and Ivan is dead but still on the server, waiting for the next wave.

`PATCH /v1/world`

```json
{
  "entities": { "131.5": null, "3.7": { "alive": false, "health": 0 } }
}
```

### The round is won

Only the winner's score is in the patch.

`PATCH /v1/world`

```json
{
  "teams": { "1": { "score": 4 } },
  "round": { "state": "ended" }
}
```

### A player leaves

Judy's entity is removed.

`PATCH /v1/world`

```json
{
  "entities": { "6.2": null }
}
```

## Good to know

- The flags carry the game's own names, so a panel can label them without knowing the map.
- A flag nobody owns has no `team`.
- Scores are points, which flags earn over time, not rounds won.
- The same person has a SteamID64 in newer games. Both forms hold the same account number, so the panel can convert one
  into the other. The plugin should not.
- The engine has no HTTP client of its own, so the plugin needs an AMX Mod X module that can send `POST`, `PUT` and
  `PATCH`.
