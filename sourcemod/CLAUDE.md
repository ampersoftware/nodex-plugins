# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this directory: the SourceMod
plugin, for Team Fortress 2, Counter-Strike: Source, Counter-Strike: Global Offensive, Day of Defeat: Source and both
Left 4 Dead games. The repo-wide agent contract is in the root `CLAUDE.md`.

## Building

Compile with `spcomp` from a SourceMod 1.12 package (`https://sm.alliedmods.net/smdrop/1.12/`). From the repo root,
run:

```shell
<sm>/addons/sourcemod/scripting/spcomp.exe -i<sm>/addons/sourcemod/scripting/include -isourcemod/scripting/include -o<out>/nodex.smx sourcemod/scripting/nodex.sp -E
```

`-E` treats warnings as errors, as CI does.

## Testing

The tests run the plugin with [sptest](https://github.com/ampersoftware/sptest) on a fake SourceMod server. From the
repo root, run:

```shell
sptest test sourcemod/scripting/...
sptest test sourcemod/scripting/... --game cstrike   # as another game
```

- `scripting/tests/` has a `<part>_test.sp` for most parts of the plugin: `chat_test.sp` tests `nodex/chat.sp`, and
  `tf_test.sp` the adapter in `nodex/games/tf.sp`. `world_test.sp` tests both `nodex/world.sp` and
  `nodex/world_sync.sp`. The helpers the adapters share, such as `nodex/weapons.sp` and `nodex/objectives.sp`, are
  tested through the adapters. `startup_test.sp` starts with the configuration already there. They are not in
  `scripting/nodex/`, because the release zip has everything in it.
- `scripting/tests/testing.sp` is what they share: helpers, and fakes of natives sptest doesn't model, such as
  `GameRules_GetProp`. `Configure()` keeps the world from being sent, so that a test counts only events; `StartWorld()`
  turns it on.
- `sptest.json` puts `scripting/include/` on the include path.
- `scripting/include/sptest/ripext.inc` is sptest's fake of REST in Pawn, vendored from sptest.
    - Request bodies are encoded as RIPExt encodes them (jansson, no flags), so the expected bodies in the tests have a
      space after `:` and `,`.
    - Requests are recorded, not sent. `RIPExtFake_Respond` answers the oldest one and runs the plugin's callback, and
      `RIPExtFake_RespondError` fails it as if the agent could not be reached. The `Respond` helper wraps both.
    - The fake doesn't record a request's timeout, so the test that checks it mocks `HTTPRequest.Timeout.set`.
- `HasEntProp` with `Prop_Send` is false until the test calls `SPTest_SetEntityNetClass`.
- sptest can't read convar flags (`ConVar.Flags`, `GetCommandFlags`), so the cvars' flags are untested.
- Behaviour that only the real game or extension shows, such as the cfg file being executed or a real HTTP request,
  still needs a real game server.

CI runs the tests on every pull request and push to `main` (`.github/workflows/run-tests.yml`, which calls sptest's
reusable workflow `sptest.yml`), once per Valve Source game sptest can run as (`tf`, `cstrike`, `csgo`, `dod`, `hl2mp`,
`left4dead`, `left4dead2`, `swarm`, `portal2`): the `sourcemod` job's matrix passes each game's folder as the workflow's
`game` input. The plugin uses no game-specific natives, so the shared tests hold on every one of them. `Setup()` in
`testing.sp` takes the games a test is for, Team Fortress 2 by default, and skips it in the others. The tests of a
game's adapter therefore run only with its `--game`.

`.github/workflows/sourcemod.yml` compiles on the same occasions with `rumblefrog/setup-sp` (1.12.x).
A tag `sourcemod-v<version>` publishes a release zip:

- the compiled plugin;
- the plugin's sources (`nodex.sp` and `nodex/`).

The zip does not include the REST in Pawn extension: server owners install it themselves.

Bump `PLUGIN_VERSION` in `scripting/nodex.sp` to match the tag.

## Configuration

SourcePawn can't read environment variables, so the plugin gets the agent's URL and token from
`cfg/sourcemod/nodex.cfg`, through the cvars `sm_nodex_url` and `sm_nodex_token`. The agent writes that file before
every start. For this, a server's template declares `<game>/cfg/sourcemod/nodex.cfg` with the `valve-cfg` parser, and
variables bound to `plugin-url` and `plugin-token`. Both cvars are `FCVAR_PROTECTED | FCVAR_DONTRECORD`.
`AutoExecConfig(false, ...)` executes the file without creating it, because the agent owns it.

`sm_nodex_debug` prints requests and answers in the server console: 1 for events, 2 for the world too. Anything new that
talks to the agent calls `Nodex_DebugRequest` and `Nodex_DebugResponse`. The token must never be printed.

## Architecture

The plugin speaks the format in `protocol/README.md`. `scripting/nodex.sp` only wires the parts together; each is a file
`#include`d into it, not a separate plugin:

| File                  | What it does                                                                     |
|-----------------------|----------------------------------------------------------------------------------|
| `nodex/json.sp`       | Helpers that build JSON and leave out what is empty                              |
| `nodex/client.sp`     | The outbox: sends events in order, with retries                                  |
| `nodex/events.sp`     | The envelope (`id`, `occurred_at`, `context`), `produces` and `reporter_started` |
| `nodex/rounds.sp`     | Numbers a map's rounds                                                           |
| `nodex/players.sp`    | Joins, leaves, teams, spawns, and the actor objects that describe anyone         |
| `nodex/chat.sp`       | Chat, and SourceMod's chat commands and shortcuts                                |
| `nodex/weapons.sp`    | Weapons in Counter-Strike and Day of Defeat, where a slot can hold several       |
| `nodex/inventory.sp`  | Compares what players hold, and reports it when it changed                       |
| `nodex/world.sp`      | The live world: its fields, and reading it                                       |
| `nodex/world_sync.sp` | Compares the world with what the agent has, and sends the difference             |
| `nodex/objectives.sp` | Control points and captures in Team Fortress 2 and Day of Defeat                 |
| `nodex/games.sp`      | The interface of a game's adapter, and which one runs                            |
| `nodex/games/tf.sp`   | Everything only Team Fortress 2 has                                              |
| `nodex/games/cs.sp`   | Both Counter-Strike games                                                        |
| `nodex/games/dod.sp`  | Day of Defeat: Source                                                            |
| `nodex/games/l4d.sp`  | Both Left 4 Dead games                                                           |

A game without an adapter reports what every Source game has: maps, players and chat. It has no rounds, kills,
inventories or world.

### Adding a game

Write `nodex/games/<game>.sp`, include it in `nodex.sp` and start it in `Nodex_SelectGame`. Its start function:

- sets the callbacks it has in `g_Game`. All are optional, and without `completePlayer` there is no world;
- calls `Nodex_RoundsStart` if the game has rounds, and then `Nodex_StartRound` and `Nodex_EndRound` from its events.
  `Nodex_DecideRound` ends it in the next frame instead, when the game counts the score or tells the reason only after
  the first event;
- hooks its events with `Nodex_HookGameEvent`, naming the types they send. That is what fills `produces`;
- if it is an adapter of several games, hooks and sends the types only the running one has with
  `Nodex_HookGameSpecificEvent` and `Nodex_SendGameSpecificEvent`, which put the game's name before the type;
- names the entity classes to show with `Nodex_TrackClass` or `Nodex_TrackClasses`, and its own fields with
  `Nodex_AddEntityAttribute` and `Nodex_AddRoundAttribute`.

Use properties and events, not a game's extension (`tf2.inc`, `cstrike.inc`): the one plugin must load in every game.
Check their names against the game's page in `protocol/examples/` and its source, and add `tests/<game>_test.sp`.

### Events

- **The outbox:**
    - requests go out one at a time, in order;
    - no answer, 429 and 5xx are retried with backoff (1 s doubling to 30 s) and hold back the requests after them;
    - any other non-2xx is dropped, and logged once a map for each type and status;
    - at most 256 requests are queued.
- **Code that hooks the game builds only the payload.** `Nodex_SendEvent` adds the rest when the event happens, before
  it
  is queued, so a retry sends the same body.
- **Before the configuration is read** on the first map, events wait in the queue. That is how `reporter_started` and
  the
  first `map_started` get out.
- **Order at the edges:** a start event sets the map or round and then sends. An end event sends and then clears it.
- **The round survives a plugin reload** in the cvar `sm_nodex_saved_round`, for 5 seconds and on the same map.
  Otherwise rounds are left out until the next map. The run and the sequence are never saved: a sequence that was behind
  would reuse ids.
- **Player tracking:**
    - A player is tracked by **userid**, never by client index, because a userid survives a map change while
      `OnClientPostAdminCheck` and `OnClientDisconnect` fire again on every map change.
    - Joins are reported once per userid. Leaves are reported only from the `player_disconnect` game event, and only for
      a reported join.
    - Bots send no `player_joined`, `player_left`, `team_changed` or `player_inventory`.
    - `id` is the SteamID64, left out until Steam validates the player.
- **Chat commands:** `basechat` stops a message with an `@` shortcut, so `OnClientSayCommand_Post` never sees it.
  `OnClientSayCommand` does, in every plugin. Both the shortcuts and the commands check access first, because a listener
  also runs for players who may not use the command.

### The world

- A record is a row of cells, and texts are numbered by `Nodex_Text`, so comparing two worlds compares cells and makes
  no
  JSON for what is the same. `NODEX_UNSET` is a field that is left out.
- It shares no queue with the events. While a request is out, or being waited for, the world is not even read.
- After no answer or a 5xx all of it is sent again, because the patch may have been applied: something it added could
  otherwise stay forever. After a 429 the next patch is enough.
- After a refused patch, all of it is sent 30 seconds later. An agent that refuses the whole world gets no more until
  the next map.

### Team Fortress 2

Checked against Valve's [published source](https://github.com/ValveSoftware/source-sdk-2013):

- `npc_hurt` is the only event with who destroyed a tank. It comes **before** the damage is taken, so the tank dies when
  `health` is not more than `damageamount`. It has no weapon name.
- `mvm_wave_failed` comes only when everyone respawns, and also when a mission loads. A lost wave therefore ends at the
  robots' `teamplay_round_win`.
- `player_builtobject` comes again when a carried building is set down (`m_bCarryDeploy`).
- `teamplay_flag_event` has a client index in `player`, not a userid, and comes before the flag goes home.
- `m_flCapPercentages` counts down from 1. `m_flLazyCapPerc`, its networked copy, is only updated now and then.
- A feigned death (Dead Ringer) sends `player_death` too, with `TF_DEATH_FEIGNED`.

Still to confirm on a running server: that every property above can be read there, how long reading a full 100-player
world takes, and that REST in Pawn sends `PUT` and `PATCH` as expected.

### The other games

Their game code is not published, so names come from the event lists of the AlliedModders wiki, property dumps and
plugins
made for these games.

**Counter-Strike** (both games):

- `site` in the bomb events is an entity, not a letter. The letter is that of the nearer of `m_bombsiteCenterA` and
  `m_bombsiteCenterB`, in the scoreboard's entity.
- The reason of a round's end is the event's `message`, without `#` and `SFUI_Notice_`. The number differs between the
  games.
- Global Offensive's variants, such as the M4A1-S, have the class of another weapon. Only the item number tells.

**Day of Defeat: Source:**

- `dod_control_point` has its number in a field SourceMod can't read (it is not in the datamap). The flag is matched to
  `m_vCPPositions` of the objective resource by position.
- The score is `m_iRoundsWon` of the team's entity. `GetTeamScore` gives the points for holding flags.
- How far a capture is, is not reported: no property is known to have it.

**Left 4 Dead** (both games):

- `round_start` can come before `OnMapStart`, so the round starts in the next frame that has a map.
- `round_end` comes twice in versus, and with `mission_lost` when everyone is down. The first reason wins.
- `player_death` also comes for creatures, with `userid` 0 and `entityid`. Only the Witch is reported.
- A Tank that dies sends `player_incapacitated` first.
- Survivors are told apart by model, because `m_survivorCharacter` means someone else on the first game's maps.

Still to confirm on running servers:

- that all these properties can be read there;
- in Counter-Strike, whether players spawn before `round_start`, which would leave their spawns without a round;
- in Day of Defeat, that `dod_win_panel` comes in the same frame as `dod_round_win`. If not, rounds have no reason;
- in Left 4 Dead, that `player_spawn` comes again when a ghost becomes real, and that `round_start` comes once for each
  attempt.

### Requests that need an answer

SourcePawn runs on the game thread, so a blocking request would freeze the server. Use a callback, and pass the userid
as
the callback's value (never the client index). When the game must wait for the answer, hold the game step with
SourceMod's mechanisms (e.g. `OnClientPreAdminCheck` returning `Plugin_Handled` and later `NotifyPostAdminCheck`). This
is not built yet; keep it apart from the outbox, with no queueing and no automatic retries.

## Conventions

- New-style SourcePawn (`#pragma semicolon 1`, `#pragma newdecls required`), 4-space indentation.
- Every function that is not a SourceMod forward is prefixed `Nodex_`, callbacks included (`Nodex_On…`). Client
  internals use `Nodex_Client…`.
- JSON handles are owned explicitly: functions that take a `JSONObject` document that they take ownership and
  `delete` it. ripext frees an `HTTPRequest` itself once it is sent (`Post`, `Put`, `Patch`).
- The REST in Pawn includes are vendored in `scripting/include/` (version 1.3.2). When upgrading, update the
  required version in `README.md` too.
- Comments explain why something is done, not what it does. Log messages are lowercase sentences.
