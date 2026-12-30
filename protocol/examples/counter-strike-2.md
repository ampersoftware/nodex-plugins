# Counter-Strike 2

Counter-Strike on the Source 2 engine. SourceMod does not run on it, so it needs its own plugin, which sends the same
messages.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                              |
|------------------|--------------------------------------------------------------------------------------------------------------|
| **Short name**   | `cs2`                                                                                                        |
| **Mod platform** | CounterStrikeSharp (C#)                                                                                      |
| **Player id**    | SteamID64, such as `76561198000000001`. Left out for bots and until Steam has validated the player.          |
| **Entity key**   | Raw entity handle (index and serial number), as a string, such as `11403265`.                                |
| **Coordinates**  | `[x, y, z]` in Hammer units (about 1.9 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis. |
| **Teams**        | `"2"` Terrorists, `"3"` Counter-Terrorists, `"1"` spectators, `"0"` none                                     |
| **Rounds**       | Yes. Numbered from 1 on each map. Warmup has no number.                                                      |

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
  "id": "e5530bb91f974e9d:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-counterstrikesharp", "version": "1.0.0" },
    "game": "cs2",
    "produces": [
      "map_started",
      "player_joined",
      "team_changed",
      "round_started",
      "player_spawned",
      "player_inventory",
      "chat_message",
      "kill",
      "cs2:bomb_planted",
      "cs2:bomb_defused",
      "cs2:bomb_exploded",
      "round_ended",
      "player_left",
      "map_ended",
      "world"
    ],
    "players": [
      { "id": "76561198000000003", "name": "Carol", "team": "3" },
      { "id": "76561198000000004", "name": "Dave", "team": "2" }
    ]
  }
}
```

### `map_started`

The server loaded `de_mirage`. Everything after it, until the next `map_started`, happened on this map. `mode` is the
game's own name for how it is played, here `competitive`.

```json
{
  "type": "map_started",
  "id": "e5530bb91f974e9d:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "de_mirage" },
  "payload": { "map": "de_mirage", "mode": "competitive" }
}
```

### `player_joined`

Erin connected and Steam validated her account, so her id is known. She has no team yet, and nothing in the event claims
otherwise. A map change does not send it again.

```json
{
  "type": "player_joined",
  "id": "e5530bb91f974e9d:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "de_mirage" },
  "payload": { "player": { "id": "76561198000000005", "name": "Erin" } }
}
```

### `team_changed`

Erin picked the Counter-Terrorists. `player.team` and `team` agree: both are the team after the change. `previous` is
left out, because she had no team before.

```json
{
  "type": "team_changed",
  "id": "e5530bb91f974e9d:4",
  "occurred_at": "2026-12-29T18:00:31Z",
  "context": { "map": "de_mirage" },
  "payload": { "player": { "id": "76561198000000005", "name": "Erin", "team": "3" }, "team": "3" }
}
```

### `round_started`

Freeze time of the first round began. `round` counts from 1 on each map, and the same number appears in the `context` of
everything that happens in the round.

```json
{
  "type": "round_started",
  "id": "e5530bb91f974e9d:5",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": { "round": 1 }
}
```

### `player_spawned`

A player entered the round. It is sent for every player at every round start, so a full server sends a burst of them.

```json
{
  "type": "player_spawned",
  "id": "e5530bb91f974e9d:6",
  "occurred_at": "2026-12-29T18:00:37Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "player": {
      "entity": "13500420",
      "class": "player",
      "id": "76561198000000005",
      "name": "Erin",
      "team": "3"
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
  "id": "e5530bb91f974e9d:7",
  "occurred_at": "2026-12-29T18:00:38Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000005", "name": "Erin", "team": "3" },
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
  "id": "e5530bb91f974e9d:8",
  "occurred_at": "2026-12-29T18:00:41Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Carol", "team": "3" },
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
  "id": "e5530bb91f974e9d:9",
  "occurred_at": "2026-12-29T18:00:46Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Dave", "team": "2" },
    "target_type": "team",
    "target_id": "2",
    "message": "rush b, no stopping"
  }
}
```

### `kill`

#### A player kills a bot

Carol shot a bot in the head through smoke, after Erin had damaged it. The attributes are the ones the game puts in its
own kill event.

```json
{
  "type": "kill",
  "id": "e5530bb91f974e9d:10",
  "occurred_at": "2026-12-29T18:01:07Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "11403265",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "3"
    },
    "victim": { "entity": "13041667", "class": "player", "name": "BOT Kyle", "team": "2", "bot": true },
    "assisters": [
      {
        "entity": "13500420",
        "class": "player",
        "id": "76561198000000005",
        "name": "Erin",
        "team": "3"
      }
    ],
    "weapon": "awp",
    "attributes": { "headshot": true, "penetrated": 0, "noscope": false, "through_smoke": true }
  }
}
```

#### Killed by the world

Dave fell to his death. Nobody is credited, so there is no `attacker`, and `weapon` is what the game itself reports.

```json
{
  "type": "kill",
  "id": "e5530bb91f974e9d:11",
  "occurred_at": "2026-12-29T18:01:13Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "victim": {
      "entity": "12058626",
      "class": "player",
      "id": "76561198000000004",
      "name": "Dave",
      "team": "2"
    },
    "weapon": "world"
  }
}
```

#### A team kill

Carol's grenade killed her teammate. The protocol has no flag for it: the two `team` values are equal, which says it
all.

```json
{
  "type": "kill",
  "id": "e5530bb91f974e9d:12",
  "occurred_at": "2026-12-29T18:01:21Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "11403265",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "3"
    },
    "victim": {
      "entity": "13500420",
      "class": "player",
      "id": "76561198000000005",
      "name": "Erin",
      "team": "3"
    },
    "weapon": "hegrenade"
  }
}
```

### `cs2:bomb_planted`

A game-specific event, so its type carries the game's short name. `site` is the letter players know the bomb site by.

```json
{
  "type": "cs2:bomb_planted",
  "id": "e5530bb91f974e9d:13",
  "occurred_at": "2026-12-29T18:01:32Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "player": { "entity": "13041667", "class": "player", "name": "BOT Kyle", "team": "2", "bot": true },
    "site": "B"
  }
}
```

### `cs2:bomb_defused`

The bomb was defused. The round ends right after it, as its own event.

```json
{
  "type": "cs2:bomb_defused",
  "id": "e5530bb91f974e9d:14",
  "occurred_at": "2026-12-29T18:01:56Z",
  "context": { "map": "de_mirage", "round": 1 },
  "payload": {
    "player": {
      "entity": "11403265",
      "class": "player",
      "id": "76561198000000003",
      "name": "Carol",
      "team": "3"
    },
    "site": "B",
    "attributes": { "kit": true }
  }
}
```

### `cs2:bomb_exploded`

The other way it can end, here in a later round. Nobody is named, because the bomb belongs to the round, not to a
player.

```json
{
  "type": "cs2:bomb_exploded",
  "id": "e5530bb91f974e9d:15",
  "occurred_at": "2026-12-29T18:03:46Z",
  "context": { "map": "de_mirage", "round": 2 },
  "payload": { "site": "A" }
}
```

### `round_ended`

The Terrorists won the second round with the bomb. `scores` holds every team's score **after** the round, by team id.

```json
{
  "type": "round_ended",
  "id": "e5530bb91f974e9d:16",
  "occurred_at": "2026-12-29T18:03:47Z",
  "context": { "map": "de_mirage", "round": 2 },
  "payload": { "round": 2, "winner": "2", "reason": "target_bombed", "scores": { "2": 1, "3": 1 } }
}
```

### `player_left`

Dave disconnected. `reason` is the game's own text, passed on untouched, and may be a localization token.

```json
{
  "type": "player_left",
  "id": "e5530bb91f974e9d:17",
  "occurred_at": "2026-12-29T18:04:17Z",
  "context": { "map": "de_mirage" },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Dave", "team": "2" },
    "reason": "NETWORK_DISCONNECT_DISCONNECT_BY_USER"
  }
}
```

### `map_ended`

The map is over and the server is about to load `de_ancient`, which it announces with its own `map_started`.

```json
{
  "type": "map_ended",
  "id": "e5530bb91f974e9d:18",
  "occurred_at": "2026-12-29T18:14:17Z",
  "context": { "map": "de_mirage" },
  "payload": { "map": "de_mirage" }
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
  "map": "de_mirage",
  "mode": "competitive",
  "teams": {
    "2": { "name": "Terrorists", "color": "#d6a54a", "score": 3 },
    "3": { "name": "Counter-Terrorists", "color": "#5b8fd6", "score": 5 }
  },
  "round": { "number": 9, "state": "running", "ends_at": "2026-12-29T18:22:40Z" },
  "entities": {
    "11403265": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000003", "name": "Carol" },
      "team": "3",
      "position": [-430, 1290, 64],
      "yaw": 182.5,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "weapon": "awp" }
    },
    "12058626": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000004", "name": "Dave" },
      "team": "2",
      "position": [-1610, 2480, 2],
      "yaw": 15,
      "alive": true,
      "health": 62,
      "max_health": 100,
      "attributes": { "weapon": "ak47" }
    },
    "13041667": {
      "kind": "player",
      "class": "player",
      "player": { "name": "BOT Kyle" },
      "bot": true,
      "team": "2",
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
  "entities": { "11403265": { "position": [-412, 1322, 64], "yaw": 171 }, "12058626": { "health": 35 } }
}
```

### A grenade is thrown

A new key means a new entity, so it carries everything needed to draw it: `kind`, `class`, `team` and `position`.

`PATCH /v1/world`

```json
{
  "entities": {
    "20775063": {
      "kind": "projectile",
      "class": "smokegrenade_projectile",
      "team": "2",
      "position": [-1590, 2470, 70]
    }
  }
}
```

### The grenade is gone

While it flew, patches held only its new `position`. Now it is removed. If a grenade moves and disappears between two
patches, only the `null` is sent.

`PATCH /v1/world`

```json
{
  "entities": { "20775063": null }
}
```

### The bomb is planted

The bomb becomes an objective on the map. The round now ends when it explodes, so `state` and `ends_at` change with it.
`ends_at` is a point in time, so the clock runs down in the panel without a patch every second.

`PATCH /v1/world`

```json
{
  "round": { "state": "bomb_planted", "ends_at": "2026-12-29T18:21:55Z" },
  "entities": {
    "21233816": {
      "kind": "objective",
      "class": "planted_c4",
      "team": "2",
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
  "teams": { "3": { "score": 6 } },
  "round": { "state": "ended" },
  "entities": { "21233816": null }
}
```

### A player leaves

Their entity is removed. The `player_left` event says why; the world only says they are no longer there.

`PATCH /v1/world`

```json
{
  "entities": { "12058626": null }
}
```

## Good to know

- Buying and money are not reported. What a player ends up with is, as `player_inventory`.
- A bot taken over by a player is still the bot's entity. The plugin should name whoever controls it.
- A player is two entities here: the controller, which lasts as long as the connection, and the pawn, which is the body
  on the map. The world is about bodies, so the key is the **pawn's** handle.
- A smoke grenade stays an entity while its smoke does, so it can sit still for a while before its `null`.
