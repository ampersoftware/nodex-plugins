# Nodex for SourceMod

Reports what happens on a game server, and what is on the map, to the Nodex agent running it. It is made for Team
Fortress 2. In other Source games it reports maps, players and chat.

Requires SourceMod 1.12 and the [REST in Pawn](https://github.com/ErikMinekus/sm-ripext) extension, which the release
zip bundles.

The plugin speaks the [Nodex game protocol](../protocol/README.md), which describes every field, and needs an agent that
supports it. The [Team Fortress 2 page](../protocol/examples/team-fortress-2.md) has an example of each message.

## Events

| Event                                         | When                                                                       | Games |
|-----------------------------------------------|----------------------------------------------------------------------------|-------|
| `reporter_started`                            | The plugin started, with the players already in the game                   | All   |
| `map_started`, `map_ended`                    | The map changed                                                            | All   |
| `player_joined`                               | A player connected, not again after a map change                           | All   |
| `player_left`                                 | A player disconnected, with the game's reason                              | All   |
| `team_changed`                                | A player changed team                                                      | All   |
| `player_spawned`                              | A player spawned, with their class in Team Fortress 2                      | All   |
| `chat_message`                                | Chat, team chat, and SourceMod's `sm_say`, `sm_chat` and similar commands  | All   |
| `round_started`, `round_ended`                | A round, or a wave in Mann vs. Machine                                     | TF2   |
| `kill`                                        | A player killed or was killed, or a tank was destroyed                     | TF2   |
| `player_inventory`                            | A player's weapons changed, at most every 10 seconds for each player       | TF2   |
| `objective_captured`                          | A control point or flag was captured                                       | TF2   |
| `tf:uber_deployed`                            | A Medic released their charge                                              | TF2   |
| `tf:building_built`, `tf:building_destroyed`  | A sentry gun, dispenser or teleporter was built or destroyed               | TF2   |
| `tf:mvm_bomb_deployed`                        | The robots delivered the bomb                                              | TF2   |
| `tf:mvm_mission_completed`                    | The last wave was won                                                      | TF2   |

The id of a player is their SteamID64, left out when Steam has not validated them. Bots are marked with `bot`, and don't
join, leave, change team or have an inventory. Silent `/` chat triggers are not reported.

Weapons are reported by class and item number, without a name. Only the game's item schema has those, and SourceMod can't
read it. Wearable items, such as shields and boots, are not in the inventory.

If the plugin is reloaded, it lists the players already in the game in `reporter_started`, without reporting their joins
again. Their leaves are still reported.

Events are sent one at a time, in the order they happened. If the agent cannot be reached, or answers 429 or 5xx, the
plugin retries the event after 1 s, then 2 s, 4 s and so on, up to every 30 s. It drops an event the agent refuses
(other 4xx). At most 256 events wait at once; newer ones are dropped while the queue is full.

## Live world

In Team Fortress 2 the plugin also keeps the agent up to date on who and what is on the map: players, sentry guns,
dispensers, teleporters, rockets, pipes, stickybombs, control points, flags, the payload cart, and the tank and bomb of
Mann vs. Machine. It sends all of it when the map starts, and then what changed, up to five times a second. Nothing of it
is queued: when the agent can't be reached, it gets the newest state afterwards.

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

Messages between two players (`sm_psay`, or `@@name` in chat) are reported too. Players may not expect others to read
them: to keep them private, set `sm_nodex_private_messages 0` in `server.cfg`.

To see what the plugin sends, set `sm_nodex_debug` in the server console. It prints each request and the agent's answer
there as they happen:

- `sm_nodex_debug 1` prints events, including those not sent because the URL or token is missing
- `sm_nodex_debug 2` also prints the live world, up to five times a second
- `sm_nodex_debug 0` turns it off, and is the default

The token is never printed, but chat, player names and SteamIDs are.

## Building

```
spcomp -i include nodex.sp
```

Run it from `scripting/`. The REST in Pawn includes are vendored in `scripting/include/`. When you upgrade the
extension, update them along with `RIPEXT_VERSION` in `.github/workflows/sourcemod.yml`.

CI compiles every push. To publish a release with the bundled extension, push a tag `sourcemod-v<version>`, and bump
`PLUGIN_VERSION` in `nodex.sp` to match.
