# Counter-Strike

The original Counter-Strike (1.6), on the GoldSrc engine. It plays like Counter-Strike: Source, but its team numbers,
ids and mod platform are different.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                       |
|------------------|-----------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `cstrike_goldsrc`                                                                                                     |
| **Mod platform** | AMX Mod X                                                                                                             |
| **Player id**    | SteamID in the engine's own form, such as `STEAM_0:1:1234567`. Left out for bots, and while it is `STEAM_ID_PENDING`. |
| **Entity key**   | Entity index and serial number, joined with a dot, such as `5.12`. The index alone is reused.                         |
| **Coordinates**  | `[x, y, z]` in engine units (about 2.5 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis.          |
| **Teams**        | `"1"` Terrorists, `"2"` Counter-Terrorists, `"3"` spectators, `"0"` none. **Not** the numbers the Source games use.   |
| **Rounds**       | Yes. Numbered from 1 on each map.                                                                                     |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Here two players
were already in. `produces` lists every event type the reporter can send, and `world` says that it keeps the live world
too.

```json
{
  "type": "reporter_started",
  "id": "91d7f8430d29ba0a:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-amxmodx", "version": "1.0.0" },
    "game": "cstrike_goldsrc",
    "produces": [
      "map_started",
      "player_joined",
      "team_changed",
      "round_started",
      "player_spawned",
      "player_inventory",
      "chat_message",
      "kill",
      "cstrike_goldsrc:bomb_planted",
      "cstrike_goldsrc:bomb_defused",
      "cstrike_goldsrc:bomb_exploded",
      "round_ended",
      "player_left",
      "map_ended",
      "world"
    ],
    "players": [
      { "id": "STEAM_0:1:1234567", "name": "Carol", "team": "2" },
      { "id": "STEAM_0:0:7654321", "name": "Dave", "team": "1" }
    ]
  }
}
```

### `map_started`

The server loaded `de_dust`. Everything after it, until the next `map_started`, happened on this map.

```json
{
  "type": "map_started",
  "id": "91d7f8430d29ba0a:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "de_dust" },
  "payload": { "map": "de_dust" }
}
```

### `player_joined`

Erin connected and Steam validated her account, so her id is known. She has no team yet, and nothing in the event claims
otherwise. A map change does not send it again.

```json
{
  "type": "player_joined",
  "id": "91d7f8430d29ba0a:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "de_dust" },
  "payload": { "player": { "id": "STEAM_0:1:2222222", "name": "Erin" } }
}
```

### `team_changed`

Erin picked the Counter-Terrorists. `player.team` and `team` agree: both are the team after the change. `previous` is
left out, because she had no team before.

```json
{
  "type": "team_changed",
  "id": "91d7f8430d29ba0a:4",
  "occurred_at": "2026-12-29T18:00:31Z",
  "context": { "map": "de_dust" },
  "payload": { "player": { "id": "STEAM_0:1:2222222", "name": "Erin", "team": "2" }, "team": "2" }
}
```

### `round_started`

Freeze time of the first round began. `round` counts from 1 on each map, and the same number appears in the `context` of
everything that happens in the round.

```json
{
  "type": "round_started",
  "id": "91d7f8430d29ba0a:5",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": { "round": 1 }
}
```

### `player_spawned`

A player entered the round. It is sent for every player at every round start, so a full server sends a burst of them.

```json
{
  "type": "player_spawned",
  "id": "91d7f8430d29ba0a:6",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": {
      "entity": "14.6",
      "class": "player",
      "id": "STEAM_0:1:2222222",
      "name": "Erin",
      "team": "2"
    }
  }
}
```

### `player_inventory`

Erin finished buying. The slots are the ones the player switches between, and one slot can hold several grenades. `clip`
is what is loaded, and `ammo` is what is carried besides it. It is the **whole** inventory, and replaces the one before.

```json
{
  "type": "player_inventory",
  "id": "91d7f8430d29ba0a:7",
  "occurred_at": "2026-12-29T18:00:38Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:2222222", "name": "Erin", "team": "2" },
    "items": [
      { "slot": "primary", "class": "m4a1", "attributes": { "clip": 30, "ammo": 90 } },
      { "slot": "secondary", "class": "usp", "attributes": { "clip": 12, "ammo": 24 } },
      { "slot": "melee", "class": "knife" },
      { "slot": "grenade", "class": "hegrenade", "count": 1 },
      { "slot": "grenade", "class": "flashbang", "count": 2 }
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
  "id": "91d7f8430d29ba0a:8",
  "occurred_at": "2026-12-29T18:00:41Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Carol", "team": "2" },
    "target_type": "all",
    "message": "glhf"
  }
}
```

#### To the team

Written with `say_team`. Only the sender's team saw it in the game, so a panel should mark it as such.

```json
{
  "type": "chat_message",
  "id": "91d7f8430d29ba0a:9",
  "occurred_at": "2026-12-29T18:00:46Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Dave", "team": "1" },
    "target_type": "team",
    "target_id": "1",
    "message": "rush b, no stopping"
  }
}
```

#### To one player

Carol used `amx_psay`, AMX Mod X's private message command, so only Dave saw it. `target_id` is the recipient's player
id. The game itself has no private messages: they exist only where a plugin adds them, and other plugins may use other
commands.

```json
{
  "type": "chat_message",
  "id": "91d7f8430d29ba0a:10",
  "occurred_at": "2026-12-29T18:00:48Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Carol", "team": "2" },
    "target_type": "player",
    "target_id": "STEAM_0:0:7654321",
    "message": "please stop spamming the chat",
    "attributes": { "command": "amx_psay" }
  }
}
```

#### An admin to everyone

Carol is an admin and made an announcement with `amx_say`. Everyone could read it, so the target is `all`, as for
ordinary chat. `attributes.command` is what tells the two apart.

```json
{
  "type": "chat_message",
  "id": "91d7f8430d29ba0a:11",
  "occurred_at": "2026-12-29T18:00:50Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:1:1234567", "name": "Carol", "team": "2" },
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
  "id": "91d7f8430d29ba0a:12",
  "occurred_at": "2026-12-29T18:00:52Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "target_type": "all",
    "message": "the server restarts at 21:00",
    "attributes": { "command": "amx_say" }
  }
}
```

#### A player to the admins

Dave asked the admins for help, by starting a team chat message with `@`. AMX Mod X shows it only to admins, as
`amx_chat` does, and it must not be reported as team chat too. A panel can treat it as a report from a player.

```json
{
  "type": "chat_message",
  "id": "91d7f8430d29ba0a:13",
  "occurred_at": "2026-12-29T18:00:54Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Dave", "team": "1" },
    "target_type": "admins",
    "message": "can someone check the player who just joined?",
    "attributes": { "command": "amx_chat" }
  }
}
```

### `kill`

#### A player kills a bot

Carol shot a bot in the head. The game's own kill message knows the weapon and whether it was a headshot, and nothing
more: there are no assists.

```json
{
  "type": "kill",
  "id": "91d7f8430d29ba0a:14",
  "occurred_at": "2026-12-29T18:01:07Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "5.12",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Carol",
      "team": "2"
    },
    "victim": { "entity": "11.1", "class": "player", "name": "Heinrich", "team": "1", "bot": true },
    "weapon": "awp",
    "attributes": { "headshot": true }
  }
}
```

#### Killed by the world

Dave fell to his death. Nobody is credited, so there is no `attacker`, and `weapon` is what the game itself reports.

```json
{
  "type": "kill",
  "id": "91d7f8430d29ba0a:15",
  "occurred_at": "2026-12-29T18:01:13Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "victim": {
      "entity": "9.3",
      "class": "player",
      "id": "STEAM_0:0:7654321",
      "name": "Dave",
      "team": "1"
    },
    "weapon": "worldspawn"
  }
}
```

#### A team kill

Carol's grenade killed her teammate. The protocol has no flag for it: the two `team` values are equal, which says it
all.

```json
{
  "type": "kill",
  "id": "91d7f8430d29ba0a:16",
  "occurred_at": "2026-12-29T18:01:21Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "5.12",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Carol",
      "team": "2"
    },
    "victim": {
      "entity": "14.6",
      "class": "player",
      "id": "STEAM_0:1:2222222",
      "name": "Erin",
      "team": "2"
    },
    "weapon": "grenade"
  }
}
```

### `cstrike_goldsrc:bomb_planted`

A game-specific event, so its type carries the game's short name. `site` is the letter players know the bomb site by.

```json
{
  "type": "cstrike_goldsrc:bomb_planted",
  "id": "91d7f8430d29ba0a:17",
  "occurred_at": "2026-12-29T18:01:32Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": { "entity": "11.1", "class": "player", "name": "Heinrich", "team": "1", "bot": true },
    "site": "B"
  }
}
```

### `cstrike_goldsrc:bomb_defused`

The bomb was defused. The round ends right after it, as its own event.

```json
{
  "type": "cstrike_goldsrc:bomb_defused",
  "id": "91d7f8430d29ba0a:18",
  "occurred_at": "2026-12-29T18:01:56Z",
  "context": { "map": "de_dust", "round": 1 },
  "payload": {
    "player": {
      "entity": "5.12",
      "class": "player",
      "id": "STEAM_0:1:1234567",
      "name": "Carol",
      "team": "2"
    },
    "site": "B",
    "attributes": { "kit": true }
  }
}
```

### `cstrike_goldsrc:bomb_exploded`

The other way it can end, here in a later round. Nobody is named, because the bomb belongs to the round, not to a
player.

```json
{
  "type": "cstrike_goldsrc:bomb_exploded",
  "id": "91d7f8430d29ba0a:19",
  "occurred_at": "2026-12-29T18:03:46Z",
  "context": { "map": "de_dust", "round": 2 },
  "payload": { "site": "A" }
}
```

### `round_ended`

The Terrorists won the second round with the bomb. `scores` holds every team's score **after** the round, by team id.

```json
{
  "type": "round_ended",
  "id": "91d7f8430d29ba0a:20",
  "occurred_at": "2026-12-29T18:03:47Z",
  "context": { "map": "de_dust", "round": 2 },
  "payload": { "round": 2, "winner": "1", "reason": "target_bombed", "scores": { "1": 1, "2": 1 } }
}
```

### `player_left`

Dave disconnected. `reason` is the game's own text, passed on untouched, and may be a localization token.

```json
{
  "type": "player_left",
  "id": "91d7f8430d29ba0a:21",
  "occurred_at": "2026-12-29T18:04:17Z",
  "context": { "map": "de_dust" },
  "payload": {
    "player": { "id": "STEAM_0:0:7654321", "name": "Dave", "team": "1" },
    "reason": "Client left the game"
  }
}
```

### `map_ended`

The map is over and the server is about to load `de_aztec`, which it announces with its own `map_started`.

```json
{
  "type": "map_ended",
  "id": "91d7f8430d29ba0a:22",
  "occurred_at": "2026-12-29T18:14:17Z",
  "context": { "map": "de_dust" },
  "payload": { "map": "de_dust" }
}
```

## World

The plugin sends players, hostages, thrown grenades and the planted bomb. It leaves out dropped weapons, shells,
ragdolls and props.

### The full world

Sent when the plugin starts, when the map changes, and whenever the agent answers a patch with 409. It holds two living
players and a dead one. A dead player stays in the world with `alive: false`, because they are still on the server.

`PUT /v1/world`

```json
{
  "map": "de_dust",
  "teams": {
    "1": { "name": "Terrorists", "color": "#d6a54a", "score": 3 },
    "2": { "name": "Counter-Terrorists", "color": "#5b8fd6", "score": 5 }
  },
  "round": { "number": 9, "state": "running", "ends_at": "2026-12-29T18:22:40Z" },
  "entities": {
    "5.12": {
      "kind": "player",
      "class": "player",
      "player": { "id": "STEAM_0:1:1234567", "name": "Carol" },
      "team": "2",
      "position": [-430, 1290, 64],
      "yaw": 182.5,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "weapon": "awp" }
    },
    "9.3": {
      "kind": "player",
      "class": "player",
      "player": { "id": "STEAM_0:0:7654321", "name": "Dave" },
      "team": "1",
      "position": [-1610, 2480, 2],
      "yaw": 15,
      "alive": true,
      "health": 62,
      "max_health": 100,
      "attributes": { "weapon": "ak47" }
    },
    "11.1": {
      "kind": "player",
      "class": "player",
      "player": { "name": "Heinrich" },
      "bot": true,
      "team": "1",
      "position": [-1802, 2611, 33],
      "yaw": 270,
      "alive": false,
      "health": 0,
      "max_health": 100
    }
  }
}
```

### Players move and get hurt

The everyday patch, up to five times a second. Only what changed is there: Carol walked and turned, Dave stood still but
lost health. A player who did neither is not in the patch at all.

`PATCH /v1/world`

```json
{
  "entities": { "5.12": { "position": [-412, 1322, 64], "yaw": 171 }, "9.3": { "health": 35 } }
}
```

### A grenade is thrown

A new key means a new entity, so it carries everything needed to draw it: `kind`, `class`, `team` and `position`.

`PATCH /v1/world`

```json
{
  "entities": {
    "112.40": { "kind": "projectile", "class": "grenade", "team": "1", "position": [-1590, 2470, 70] }
  }
}
```

### The grenade is gone

While it flew, patches held only its new `position`. Now it is removed. If a grenade moves and disappears between two
patches, only the `null` is sent.

`PATCH /v1/world`

```json
{
  "entities": { "112.40": null }
}
```

### The bomb is planted

The bomb becomes an objective on the map. The round now ends when it explodes, so `state` and `ends_at` change with it.
`ends_at` is a point in time, so the clock runs down in the panel without a patch every second. The engine uses the
class `grenade` for the bomb too, so here `kind` and `objective.type` are what tell it apart.

`PATCH /v1/world`

```json
{
  "round": { "state": "bomb_planted", "ends_at": "2026-12-29T18:21:55Z" },
  "entities": {
    "118.2": {
      "kind": "objective",
      "class": "grenade",
      "team": "1",
      "position": [-1520, 2660, 4],
      "objective": { "type": "bomb", "site": "B" }
    }
  }
}
```

### The round ends

Scores live under `teams`, by team id, so one can change without repeating the other. The bomb is removed with the
round.

`PATCH /v1/world`

```json
{
  "teams": { "2": { "score": 6 } },
  "round": { "state": "ended" },
  "entities": { "118.2": null }
}
```

### A player leaves

Their entity is removed. The `player_left` event says why; the world only says they are no longer there.

`PATCH /v1/world`

```json
{
  "entities": { "9.3": null }
}
```

## Good to know

- Buying and money are not reported. What a player ends up with is, as `player_inventory`.
- The same person has a SteamID64 in newer games. Both forms hold the same account number, so the panel can convert one
  into the other. The plugin should not.
- The engine has no HTTP client of its own, so the plugin needs an AMX Mod X module that can send `POST`, `PUT` and
  `PATCH`.
