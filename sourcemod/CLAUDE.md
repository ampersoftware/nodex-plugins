# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this directory: the SourceMod
plugin for Team Fortress 2. The repo-wide agent contract is in the root `CLAUDE.md`.

## Building

Compile with `spcomp` from a SourceMod 1.12 package (`https://sm.alliedmods.net/smdrop/1.12/`). From the repo root,
run:

```shell
<sm>/addons/sourcemod/scripting/spcomp.exe -i<sm>/addons/sourcemod/scripting/include -isourcemod/scripting/include -o<out>/nodex.smx sourcemod/scripting/nodex.sp -E
```

`-E` treats warnings as errors, as CI does.

## Testing

`scripting/nodex_test.sp` tests the plugin with [sptest](https://github.com/ampersoftware/sptest), which runs it on a
fake SourceMod server. From the repo root, run:

```shell
sptest test sourcemod/scripting/nodex_test.sp
```

- `scripting/include/sptest/ripext.inc` is sptest's fake of REST in Pawn, vendored from sptest.
  - Request bodies are encoded as RIPExt encodes them (jansson, no flags), so the expected bodies in the tests have a
    space after `:` and `,`.
  - Requests are recorded, not sent. `RIPExtFake_Respond` answers the oldest one and runs the plugin's callback, and
    `RIPExtFake_RespondError` fails it as if the agent could not be reached. The `Respond` helper wraps both.
  - The fake doesn't record a request's timeout, so the test that checks it mocks `HTTPRequest.Timeout.set`.
- sptest doesn't model `TrimString`, so the test file fakes it.
- sptest can't read convar flags (`ConVar.Flags`, `GetCommandFlags`), so the cvars' flags are untested.
- Behaviour that only the real game or extension shows, such as the cfg file being executed or a real HTTP request,
  still needs a TF2 server.

CI runs the tests on every push and pull request (`.github/workflows/run-tests.yml`, which calls sptest's reusable
workflow `sptest.yml`), once per Valve Source game sptest can run as (`tf`, `cstrike`, `csgo`, `dod`, `hl2mp`,
`left4dead`, `left4dead2`, `swarm`, `portal2`): the `sourcemod` job's matrix passes each game's folder as the
workflow's `game` input. The plugin uses no game-specific natives, so the same tests hold on every one of them; a test
that only makes sense on some games checks `GetEngineVersion()` and calls `SPTest_Skip`. `.github/workflows/sourcemod.yml` compiles on every push with `rumblefrog/setup-sp` (1.12.x).
A tag `sourcemod-v<version>` publishes a release zip:
- the compiled plugin;
- the plugin's sources (`nodex.sp` and `nodex/`);
- the Linux REST in Pawn extension at `RIPEXT_VERSION`.

Bump `PLUGIN_VERSION` in `scripting/nodex.sp` to match the tag.

## Configuration

SourcePawn can't read environment variables, so the plugin gets the agent's URL and token from
`cfg/sourcemod/nodex.cfg`, through the cvars `sm_nodex_url` and `sm_nodex_token`. The agent writes that file before
every start. For this, the TF2 template declares `tf/cfg/sourcemod/nodex.cfg` with the `valve-cfg` parser, and
variables bound to `plugin-url` and `plugin-token`. Both cvars are `FCVAR_PROTECTED | FCVAR_DONTRECORD`.
`AutoExecConfig(false, ...)` executes the file without creating it, because the agent owns it.

## Architecture

- `scripting/nodex.sp` is the game side. It creates the cvars, hooks the game, tracks players and builds event
  payloads.
- `scripting/nodex/client.sp` is the agent client, `#include`d into `nodex.sp` (not a separate plugin). It is an
  **outbox**:
  - requests go out one at a time, in order;
  - no answer, 429 and 5xx are retried with backoff (1 s doubling to 30 s) and hold back the requests after them;
  - any other non-2xx is dropped;
  - at most 256 requests are queued.

  New endpoints are thin wrappers over `Nodex_Post(path, body, label)`, like `Nodex_SendEvent`.
- **Player tracking:**
  - A player is tracked by **userid**, never by client index, because a userid survives a map change while
    `OnClientPostAdminCheck` and `OnClientDisconnect` fire again on every map change.
  - Joins are reported once per userid. Leaves are reported only from the `player_disconnect` game event, and only for
    a reported join.
  - Bots are never reported. On a reload, the plugin records the players already in game without reporting them.
  - `id` is the SteamID64, left out until Steam validates the player.
- **Requests that need an answer:** SourcePawn runs on the game thread, so a blocking request would freeze the
  server. Use a callback, and pass the userid as the callback's value (never the client index). When the game must
  wait for the answer, hold the game step with SourceMod's mechanisms (e.g. `OnClientPreAdminCheck` returning
  `Plugin_Handled` and later `NotifyPostAdminCheck`). This is not built yet; keep it apart from the outbox, with no
  queueing and no automatic retries.

## Conventions

- New-style SourcePawn (`#pragma semicolon 1`, `#pragma newdecls required`), 4-space indentation.
- Every function that is not a SourceMod forward is prefixed `Nodex_`, callbacks included (`Nodex_On…`). Client
  internals use `Nodex_Client…`.
- JSON handles are owned explicitly: functions that take a `JSONObject` document that they take ownership and
  `delete` it. ripext frees an `HTTPRequest` itself after `Post`/`Get`.
- The REST in Pawn includes are vendored in `scripting/include/` (version 1.3.2). When upgrading, update them together
  with `RIPEXT_VERSION` in the workflow.
- Comments explain why something is done, not what it does. Log messages are lowercase sentences.
