# Left 4 Dead

Four survivors against hordes, special infected and an AI director. It is the first game here where most attackers are
not people.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                                                                                                                |
|------------------|--------------------------------------------------------------------------------------------------------------------------------|
| **Short name**   | `left4dead`                                                                                                                    |
| **Mod platform** | SourceMod, the same plugin as Team Fortress 2                                                                                  |
| **Player id**    | SteamID64, such as `76561198000000001`. Left out for bots and until Steam has validated the player.                            |
| **Entity key**   | Entity reference (index and serial number), as a string, such as `-2145386493`. Never the bare index, which the engine reuses. |
| **Coordinates**  | `[x, y, z]` in Hammer units (about 1.9 cm). Z is up. `yaw` is in degrees, counter-clockwise from the X axis.                   |
| **Teams**        | `"2"` Survivors, `"3"` Infected, `"1"` spectators, `"0"` none                                                                  |
| **Rounds**       | Yes. A round is one attempt at a chapter, numbered from 1 on each map. A wipe starts the next one.                             |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The first event of every run. The plugin says who it is and which game it runs in, and lists the players already
connected, so a plugin reloaded in the middle of a game doesn't have to pretend they all just joined. Louis is a
survivor played by the game, so there is a name and no id. `produces` lists every event type the reporter can send, and
`world` says that it keeps the live world too.

```json
{
  "type": "reporter_started",
  "id": "aa40c17b4bd5ec24:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-sourcemod", "version": "1.0.0" },
    "game": "left4dead",
    "produces": [
      "map_started",
      "player_joined",
      "team_changed",
      "round_started",
      "player_spawned",
      "player_inventory",
      "chat_message",
      "left4dead:player_incapacitated",
      "left4dead:player_revived",
      "kill",
      "round_ended",
      "player_left",
      "map_ended",
      "world"
    ],
    "players": [
      { "id": "76561198000000003", "name": "Erin", "team": "2" },
      { "name": "Louis", "team": "2", "bot": true }
    ]
  }
}
```

### `map_started`

The server loaded the chapter `l4d_hospital01_apartment`. A campaign is several maps, one after another. `mode` is the
game's own name for how it is played, here `versus`.

```json
{
  "type": "map_started",
  "id": "aa40c17b4bd5ec24:2",
  "occurred_at": "2026-12-29T18:00:02Z",
  "context": { "map": "l4d_hospital01_apartment" },
  "payload": { "map": "l4d_hospital01_apartment", "mode": "versus" }
}
```

### `player_joined`

Frank connected.

```json
{
  "type": "player_joined",
  "id": "aa40c17b4bd5ec24:3",
  "occurred_at": "2026-12-29T18:00:22Z",
  "context": { "map": "l4d_hospital01_apartment" },
  "payload": { "player": { "id": "76561198000000004", "name": "Frank" } }
}
```

### `team_changed`

Frank joined the Infected, which only people in versus mode can.

```json
{
  "type": "team_changed",
  "id": "aa40c17b4bd5ec24:4",
  "occurred_at": "2026-12-29T18:00:30Z",
  "context": { "map": "l4d_hospital01_apartment" },
  "payload": { "player": { "id": "76561198000000004", "name": "Frank", "team": "3" }, "team": "3" }
}
```

### `round_started`

The survivors can leave the safe room. This is their first attempt.

```json
{
  "type": "round_started",
  "id": "aa40c17b4bd5ec24:5",
  "occurred_at": "2026-12-29T18:00:50Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": { "round": 1 }
}
```

### `player_spawned`

#### A person as a special infected

Frank spawned as a Hunter. `attributes.infected` says which special infected a player is.

```json
{
  "type": "player_spawned",
  "id": "aa40c17b4bd5ec24:6",
  "occurred_at": "2026-12-29T18:01:25Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2143289342",
      "class": "player",
      "id": "76561198000000004",
      "name": "Frank",
      "team": "3"
    },
    "attributes": { "infected": "hunter" }
  }
}
```

#### The Tank

The game spawned a Tank. In the engine a Tank is a player entity even when no person plays it, so it is reported the way
a bot is: a name and no `id`.

```json
{
  "type": "player_spawned",
  "id": "aa40c17b4bd5ec24:7",
  "occurred_at": "2026-12-29T18:02:25Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "entity": "-2136997875", "class": "player", "name": "Tank", "team": "3", "bot": true },
    "attributes": { "infected": "tank" }
  }
}
```

### `player_inventory`

Erin picked up a first aid kit. It is the survivors who carry things: the infected have no inventory, so none is sent
for them. It is the **whole** inventory, and replaces the one before.

```json
{
  "type": "player_inventory",
  "id": "aa40c17b4bd5ec24:8",
  "occurred_at": "2026-12-29T18:02:26Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Erin", "team": "2" },
    "items": [
      { "slot": "primary", "class": "weapon_autoshotgun", "attributes": { "clip": 10, "ammo": 128 } },
      { "slot": "secondary", "class": "weapon_pistol" },
      { "slot": "throwable", "class": "weapon_pipe_bomb" },
      { "slot": "medical", "class": "weapon_first_aid_kit" },
      { "slot": "pills", "class": "weapon_pain_pills" }
    ]
  }
}
```

### `chat_message`

#### To everyone

Written with `say`, so both teams see it.

```json
{
  "type": "chat_message",
  "id": "aa40c17b4bd5ec24:9",
  "occurred_at": "2026-12-29T18:02:29Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Frank", "team": "3" },
    "target_type": "all",
    "message": "run"
  }
}
```

#### To the team

Written with `say_team`. Only the survivors saw it in the game.

```json
{
  "type": "chat_message",
  "id": "aa40c17b4bd5ec24:10",
  "occurred_at": "2026-12-29T18:02:32Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Erin", "team": "2" },
    "target_type": "team",
    "target_id": "2",
    "message": "molotov on the tank!!"
  }
}
```

#### To one player

Frank used `sm_psay`, SourceMod's private message command, so only Erin saw it. `target_id` is the recipient's player
id. The game itself has no private messages: they exist only where a plugin adds them, and other plugins may use other
commands.

```json
{
  "type": "chat_message",
  "id": "aa40c17b4bd5ec24:11",
  "occurred_at": "2026-12-29T18:02:34Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Frank", "team": "3" },
    "target_type": "player",
    "target_id": "76561198000000003",
    "message": "please stop spamming the chat",
    "attributes": { "command": "sm_psay" }
  }
}
```

#### An admin to everyone

Frank is an admin and made an announcement with `sm_say`. Everyone could read it, so the target is `all`, as for
ordinary chat. `attributes.command` is what tells the two apart.

```json
{
  "type": "chat_message",
  "id": "aa40c17b4bd5ec24:12",
  "occurred_at": "2026-12-29T18:02:36Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Frank", "team": "3" },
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
  "id": "aa40c17b4bd5ec24:13",
  "occurred_at": "2026-12-29T18:02:38Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "target_type": "all",
    "message": "the server restarts at 21:00",
    "attributes": { "command": "sm_say" }
  }
}
```

#### A player to the admins

Erin asked the admins for help, by starting a team chat message with `@`. SourceMod shows it only to admins, as
`sm_chat` does, and it must not be reported as team chat too. A panel can treat it as a report from a player.

```json
{
  "type": "chat_message",
  "id": "aa40c17b4bd5ec24:14",
  "occurred_at": "2026-12-29T18:02:40Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": { "id": "76561198000000003", "name": "Erin", "team": "2" },
    "target_type": "admins",
    "message": "can someone check the player who just joined?",
    "attributes": { "command": "sm_chat" }
  }
}
```

### `left4dead:player_incapacitated`

A survivor went down but is not dead, so this is not a `kill`. A teammate can still help them up.

```json
{
  "type": "left4dead:player_incapacitated",
  "id": "aa40c17b4bd5ec24:15",
  "occurred_at": "2026-12-29T18:02:41Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2145386491",
      "class": "player",
      "id": "76561198000000003",
      "name": "Erin",
      "team": "2"
    },
    "attacker": { "entity": "-2136997875", "class": "player", "name": "Tank", "team": "3", "bot": true },
    "weapon": "tank_claw"
  }
}
```

### `left4dead:player_revived`

Louis helped Erin up. `by` is who did it.

```json
{
  "type": "left4dead:player_revived",
  "id": "aa40c17b4bd5ec24:16",
  "occurred_at": "2026-12-29T18:02:53Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "player": {
      "entity": "-2145386491",
      "class": "player",
      "id": "76561198000000003",
      "name": "Erin",
      "team": "2"
    },
    "by": { "entity": "-2144337916", "class": "player", "name": "Louis", "team": "2", "bot": true }
  }
}
```

### `kill`

#### A survivor kills a special infected

Erin shot Frank, who was a Hunter, in the head.

```json
{
  "type": "kill",
  "id": "aa40c17b4bd5ec24:17",
  "occurred_at": "2026-12-29T18:03:08Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "attacker": {
      "entity": "-2145386491",
      "class": "player",
      "id": "76561198000000003",
      "name": "Erin",
      "team": "2"
    },
    "victim": {
      "entity": "-2143289342",
      "class": "player",
      "id": "76561198000000004",
      "name": "Frank",
      "team": "3"
    },
    "weapon": "autoshotgun",
    "attributes": { "headshot": true }
  }
}
```

#### The Tank kills a survivor

The Tank killed Louis. Neither side is a person, yet the event has the same shape. The two entity keys tell exactly who
they were.

```json
{
  "type": "kill",
  "id": "aa40c17b4bd5ec24:18",
  "occurred_at": "2026-12-29T18:03:15Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "attacker": { "entity": "-2136997875", "class": "player", "name": "Tank", "team": "3", "bot": true },
    "victim": { "entity": "-2144337916", "class": "player", "name": "Louis", "team": "2", "bot": true },
    "weapon": "tank_claw"
  }
}
```

#### The Witch kills a survivor

Erin startled the Witch. She is a real non-player entity: `class` says what she is, and there is no name, id or team.

```json
{
  "type": "kill",
  "id": "aa40c17b4bd5ec24:19",
  "occurred_at": "2026-12-29T18:03:55Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": {
    "attacker": { "entity": "-2127560690", "class": "witch" },
    "victim": {
      "entity": "-2145386491",
      "class": "player",
      "id": "76561198000000003",
      "name": "Erin",
      "team": "2"
    },
    "weapon": "witch"
  }
}
```

### `round_ended`

All survivors are down. The Infected win this attempt, and the chapter starts over with round 2.

```json
{
  "type": "round_ended",
  "id": "aa40c17b4bd5ec24:20",
  "occurred_at": "2026-12-29T18:04:00Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 1 },
  "payload": { "round": 1, "winner": "3", "reason": "survivors_dead" }
}
```

### `player_left`

Frank left during the second attempt, so the `context` says round 2. Its `round_started` is not shown here.

```json
{
  "type": "player_left",
  "id": "aa40c17b4bd5ec24:21",
  "occurred_at": "2026-12-29T18:04:30Z",
  "context": { "map": "l4d_hospital01_apartment", "round": 2 },
  "payload": {
    "player": { "id": "76561198000000004", "name": "Frank", "team": "3" },
    "reason": "Disconnect by user."
  }
}
```

### `map_ended`

On the second attempt the survivors reached the next safe room, and the server moves on to the next chapter.

```json
{
  "type": "map_ended",
  "id": "aa40c17b4bd5ec24:22",
  "occurred_at": "2026-12-29T18:16:10Z",
  "context": { "map": "l4d_hospital01_apartment" },
  "payload": { "map": "l4d_hospital01_apartment" }
}
```

## World

The plugin sends survivors, special infected, the Tank, the Witch and thrown items. Common infected come last: a horde
is dozens of entities, so they are sent only while the world is below its entity limit.

### The full world

Sent when the plugin starts, when the map changes, and whenever the agent answers a patch with 409. It shows a survivor,
a survivor bot, a Tank and a Witch. Note the difference: the Tank is a `player` without an id, the Witch is an `npc`.

`PUT /v1/world`

```json
{
  "map": "l4d_hospital01_apartment",
  "mode": "versus",
  "teams": {
    "2": { "name": "Survivors", "color": "#6f9fc8" },
    "3": { "name": "Infected", "color": "#b04a3a" }
  },
  "round": { "number": 1, "state": "running" },
  "entities": {
    "-2145386491": {
      "kind": "player",
      "class": "player",
      "player": { "id": "76561198000000003", "name": "Erin" },
      "team": "2",
      "position": [1980, 310, 8],
      "yaw": 0,
      "alive": true,
      "health": 100,
      "max_health": 100,
      "attributes": { "survivor": "zoey" }
    },
    "-2144337916": {
      "kind": "player",
      "class": "player",
      "player": { "name": "Louis" },
      "bot": true,
      "team": "2",
      "position": [1920, 280, 8],
      "yaw": 10,
      "alive": true,
      "health": 71,
      "max_health": 100,
      "attributes": { "survivor": "louis" }
    },
    "-2136997875": {
      "kind": "player",
      "class": "player",
      "player": { "name": "Tank" },
      "bot": true,
      "team": "3",
      "position": [2600, 320, 8],
      "yaw": 180,
      "alive": true,
      "health": 4000,
      "max_health": 4000,
      "attributes": { "infected": "tank" }
    },
    "-2127560690": {
      "kind": "npc",
      "class": "witch",
      "position": [905, -1210, 16],
      "yaw": 40,
      "alive": true,
      "health": 1000,
      "max_health": 1000
    }
  }
}
```

### The Tank charges in

It moves and loses health. Everything else stands still, so it is not in the patch.

`PATCH /v1/world`

```json
{
  "entities": { "-2136997875": { "position": [2380, 316, 8], "health": 3410 } }
}
```

### A survivor goes down

An incapacitated survivor is still alive, with a separate pool of health. The game-specific part is in `attributes`.

`PATCH /v1/world`

```json
{
  "entities": { "-2145386491": { "health": 300, "attributes": { "incapacitated": true } } }
}
```

### They are helped up

`null` removes the attribute, which is the same as saying it no longer applies.

`PATCH /v1/world`

```json
{
  "entities": { "-2145386491": { "health": 30, "attributes": { "incapacitated": null } } }
}
```

### A pipe bomb is thrown

A new entity, so it carries everything needed to draw it.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2090860544": {
      "kind": "projectile",
      "class": "pipe_bomb_projectile",
      "team": "2",
      "position": [2010, 312, 60]
    }
  }
}
```

### A horde arrives

Common infected appear like any other entity. `infected` is their class, and they have no names.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2118123520": { "kind": "npc", "class": "infected", "position": [2210, 500, 8], "alive": true },
    "-2117074943": { "kind": "npc", "class": "infected", "position": [2235, 520, 8], "alive": true }
  }
}
```

### Things die

The Tank's body stays for a moment, so it is dead rather than gone. The common infected and the thrown item are removed
at once.

`PATCH /v1/world`

```json
{
  "entities": {
    "-2136997875": { "alive": false, "health": 0 },
    "-2090860544": null,
    "-2118123520": null,
    "-2117074943": null
  }
}
```

## Good to know

- Common infected killed by survivors are **not** reported one by one. A horde would be hundreds of `kill` events that
  say almost nothing.
- A survivor bot takes over when a person leaves or idles. The entity stays, and its `player` changes to the bot's name
  with the `id` removed.
- `attributes.survivor` is the character, which is not the player's name.
- An infected player choosing where to spawn is in the world with `attributes.ghost`. `player_spawned` comes only when
  they have spawned.
- `reason` of `round_ended` is `survivors_dead`, `safe_room_reached` or `finale_won`. In versus and other modes the game
  may not say how a round ended or who won it, and then `reason` and `winner` are left out.
