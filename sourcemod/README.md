# Nodex for SourceMod

Reports players joining and leaving, and chat, from a Team Fortress 2 server to the Nodex agent running it.

Requires SourceMod 1.12 and the [REST in Pawn](https://github.com/ErikMinekus/sm-ripext) extension, which the release
zip bundles.

## Events

| Event           | When                                                                                | Payload                              |
| --------------- | ----------------------------------------------------------------------------------- | ------------------------------------ |
| `player_joined` | A player passed the admin check, once per connection (not again after a map change) | `name`, `id`                         |
| `player_left`   | A player disconnected (`player_disconnect`), only if their join was reported        | `name`, `id`, `reason`               |
| `chat_message`  | A player wrote in the chat or team chat, except silent `/` chat triggers            | `name`, `id`, `message`, `team_only` |

`id` is the SteamID64, left out when Steam has not validated the player. Bots are never reported.

`reason` is the game's disconnect reason, such as `Disconnect by user.`, a kick message or a timeout. The game sometimes
sends a localization token instead, such as `#TF_Idle_kicked`, which is passed on as it is. A blank reason is left out.
`team_only` is `true` for team chat (`say_team`) and `false` for chat everyone sees. The agent ignores both fields until
it reads them.

If the plugin is reloaded, it records the players already in the game without reporting their joins again, so their
leaves are still reported.

Events are sent one at a time, in the order they happened. If the agent cannot be reached, or answers 429 or 5xx, the
plugin retries the event after 1 s, then 2 s, 4 s and so on, up to every 30 s. It drops an event the agent refuses
(other 4xx). At most 256 events wait at once; newer ones are dropped while the queue is full.

## Configuration

The plugin reads `cfg/sourcemod/nodex.cfg`:

```
sm_nodex_token "<server id>.<secret>"
sm_nodex_url "http://172.18.0.1:3401"
```

You don't edit this file. The agent creates a new token on every start, so the TF2 template must have the agent write
the file:

- declare a `valve-cfg` config file at `tf/cfg/sourcemod/nodex.cfg`
- add the variable `sm_nodex_url`, bound to `plugin-url`
- add the variable `sm_nodex_token`, bound to `plugin-token`

Before each start, the agent rotates the token and then writes both values. Both cvars are `FCVAR_PROTECTED`, so
clients never receive them.

## Building

```
spcomp -i include nodex.sp
```

Run it from `scripting/`. The REST in Pawn includes are vendored in `scripting/include/`. When you upgrade the
extension, update them along with `RIPEXT_VERSION` in `.github/workflows/sourcemod.yml`.

CI compiles every push. To publish a release with the bundled extension, push a tag `sourcemod-v<version>`, and bump
`PLUGIN_VERSION` in `nodex.sp` to match.
