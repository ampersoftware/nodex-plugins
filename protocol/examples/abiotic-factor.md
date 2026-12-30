# Abiotic Factor

A cooperative survival game on Unreal Engine 5. The game has had official mod support since October 2026, but it
is not yet known whether a mod can report to the agent, so **there is no plugin yet**. For now, what little is known
comes from the server's console output, which the agent reads itself.

[All games](README.md) · [Protocol](../README.md)

## At a glance

|                  |                                            |
|------------------|--------------------------------------------|
| **Short name**   | `abioticfactor`                            |
| **Mod platform** | Official, via mod.io. Not used yet.        |
| **Player id**    | Never known. The console gives only names. |
| **Entity key**   | None.                                      |
| **Coordinates**  | None.                                      |
| **Teams**        | None.                                      |
| **Rounds**       | No.                                        |

## Events

Each example is the whole body of a `POST /v1/events` request. They follow one another in time, as one server would
send them.

### `reporter_started`

The agent started reading the console. The reporter is the agent's reader, not a plugin. Nobody can be listed in
`players`, because the console does not say who is already there. `produces` lists every event type the reporter can
send. `world` is not among them, so there is no live map.

```json
{
  "type": "reporter_started",
  "id": "60bd7c4b9a0c4cb5:1",
  "occurred_at": "2026-12-29T18:00:00Z",
  "payload": {
    "reporter": { "name": "nodex-console", "version": "1.0.0" },
    "game": "abioticfactor",
    "produces": ["player_joined", "player_left"],
    "players": []
  }
}
```

### `player_joined`

The console said that Peggy joined. There is no id to send, so there is none in the event. There is no `context` either,
because the console names no map.

```json
{
  "type": "player_joined",
  "id": "60bd7c4b9a0c4cb5:2",
  "occurred_at": "2026-12-29T18:00:20Z",
  "payload": { "player": { "name": "Peggy" } }
}
```

### `player_left`

Peggy left. The name is the only link to the join.

```json
{
  "type": "player_left",
  "id": "60bd7c4b9a0c4cb5:3",
  "occurred_at": "2026-12-29T18:50:20Z",
  "payload": { "player": { "name": "Peggy" } }
}
```

## World

There is none. The console never says where anyone is, so nothing calls `PUT` or `PATCH /v1/world` and the panel should
not offer a map for this game.

## Good to know

- Without an id, two visits by the same name can't be proven to be the same person. Statistics per player are not
  reliable.
- Official mod support arrived with
  [Community Update #5](https://store.steampowered.com/news/app/427410/view/705534727891717221). Mods are made in the
  official Mod Editor and shared through mod.io.
- Before a plugin can be planned, someone has to check on a dedicated server that a mod runs there, can send HTTP
  requests with an `Authorization` header, and can read the agent's URL and token from environment variables or a config
  file.
- If a plugin turns out to be possible, this game needs nothing new from the protocol: players, creatures and positions
  fit as they do on the [Valheim](valheim.md) page.
