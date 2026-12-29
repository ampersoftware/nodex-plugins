# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with the Nodex game protocol: what it is for,
what was decided and why. The repo-wide rules are in the root `CLAUDE.md`. **This repository is public**, and they apply
here too.

## What the protocol is for

One way for any game server to tell the agent, and through it the panel:

1. **Events:** something happened, such as a kill, a chat message or a player joining. They are stored and counted.
2. **The world:** what is on the map right now, for a live view. Only the latest state matters.

It must fit every game Nodex supports. A new game, or a new event only one game has, must not need a change to the agent.
A new shared type or field does.

## Status

**The SourceMod plugin speaks this format**, in full for the six games it supports (see [Games](#games)) and with the
events every game shares elsewhere.
It has been tested on a fake server only, not yet with a real one. The agent has to support it before the plugin is
released: the older format had three event types, no ids, no context and no world.

| File                 | What it is for                                         |
|----------------------|--------------------------------------------------------|
| `README.md`          | Defines the format: every field, limit and status code |
| `examples/README.md` | Explains it, and why it is so, for every game          |
| `examples/<game>.md` | Every event and world update of one game               |

They describe the same design. When it changes, change all three.

How the SourceMod plugin is built, and what it does per game, is in `sourcemod/CLAUDE.md`.

## Decisions

### Events

- **One request for each event, no batching.** Servers have up to about 100 players. The worst case is about 5 chat
  messages and 20 kills a second, which single requests can carry.
- **The agent validates every shared type**, its payload included, and answers 422 for one it doesn't know. Panels can
  then rely on what they get. A new shared type or field therefore needs an agent release before a plugin sends it.
- **Types only one game has** start with its short name, such as `tf:uber_deployed`. The agent checks only their envelope,
  which lets a plugin add them without an agent release.
- **`id` is `<run>:<sequence>`.** The run is 16 random hexadecimal characters, new each time the reporter starts. It
  lets the agent drop a retry it already took. Events arrive in order, so the agent only needs the last sequence of each
  run. Never restore a run after a reload: if its sequence were behind, new events would be dropped as duplicates.
- **`context` is added in one shared place, when the event happens.** `round` is there only from `round_started` to
  `round_ended`. An unknown round is left out, never guessed.
- **`reporter_started`, not `source_started`.** "Source" is confusing next to the Source engine. It is not
  `plugin_started` either, because the agent's own console reader can be a reporter. Do not use "source" in this sense
  anywhere.

- **`produces`** in `reporter_started` tells the panel what a server can offer, such as a live map. It also settles which
  reporter counts when two send the same type: the plugin, for as long as it runs.

### Ids

- **Ids are what the game uses**, as opaque strings: no prefix, no conversion, no parsing. They are strings because many
  are too large for a JavaScript number.
- **A player id is the persistent account id**, never a connection or slot number. It is unique only within its game.
- **An entity key must not be reused** while someone could still remember the old entity. On Source that means the
  entity reference, with its serial number, and never the bare index.
- **No made-up session ids.** Players without an id are known by name only, and that is accepted.

### Who took part

- Killers and victims are not always people. Players, bots and creatures all use the same object, with `entity`,
  `class`, `id`, `name`, `team` and `bot`.
- **`bot: true`** is for player entities the game controls. It is needed because a missing `id` can also mean a person
  the platform has not validated yet. A creature, such as a Witch or a Mann vs. Machine tank, is an `npc` and not a bot.

### Chat

- **`target_type` and `target_id`** replaced `channel`, so that messages between players can be followed. The shared
  types are `all`, `team`, `admins` and `player`. A game can have its own, such as `valheim:nearby`.
- An admin's announcement is a message to `all` with `attributes.command`. A message without a `player` is the server's.
- **Private messages are on by default**, and the server's owner can turn them off, because players may not expect
  others to read them. Announcements and messages to the admins are always sent.

### Inventories

- **`player_inventory` is an event, not part of the world.** The agent then needs nothing special for it, and the panel
  still has it after the player left.
- **It is always the whole inventory**, at most once every 10 seconds for each player. Every change would be far too many
  in games such as Minecraft. Ammunition alone is not a change.
- Valheim has none, because its server never sees inventories.

### Rounds and modes

- `round` counts attempts within a map. A chapter in Left 4 Dead or a wave in Mann vs. Machine that is tried again is a
  new round. Which wave it is goes in `attributes`.
- `mode` is the game's own name for how it is played. It is left out in games and modes that need none.

### The world

- **`PUT /v1/world` replaces it, `PATCH /v1/world` changes it** by JSON Merge Patch. A patch alone is not enough: the
  agent answers 409 when it has no world, such as after a restart, and the plugin then sends all of it.
- **Values are absolute**, so sending a patch twice does no harm. The plugin compares with the last world the agent
  accepted, and queues nothing.
- **It never shares a queue with events**, or old positions would hold back kills and chat.
- **Up to five updates a second.** At two, a rocket would hardly be seen.
- **`kind` is a small shared list** so that the panel can draw any game. `class` is the game's own name. Do not add a
  kind for one game's sake.
- **Plugins choose what to send.** Players always, and then only what someone watching cares about.
- **Coordinates are the game's own.** The panel knows each game's axes and units.
- Entities have a `world` for games with several dimensions at once, such as Minecraft.

### Limits planned for the agent

Events 6,000 a minute and world updates 600 a minute, counted apart, and a body of up to 128 KiB so that a full world
fits.

## Games

SourceMod covers Team Fortress 2, Counter-Strike: Source, Global Offensive, Day of Defeat: Source and both Left 4 Dead
games. AMX Mod X covers Counter-Strike, Day of Defeat and Team Fortress Classic. Counter-Strike 2 needs
CounterStrikeSharp, and Valheim needs BepInEx.

- **Order proposed:** Team Fortress 2, then Left 4 Dead 2, which tests killers that are not people with the same plugin,
  then Counter-Strike 2, which tests the protocol outside SourceMod.
- **Minecraft** is out of scope for now. Its page only shows that the protocol fits.
- **Abiotic Factor** has no mod platform, so it has only joins and leaves, by name.
- **Valheim** may miss kills, because the players' own games simulate the creatures.

## To confirm on a running server

The examples were written from knowledge of the games, not from captured data. Check the names of classes, weapons,
events and commands before relying on them, and correct the game's page when one is wrong. Also open:

- whether an HTTP module for AMX Mod X can send `PUT` and `PATCH`.

## Editing the examples

- **Change the shape everywhere at once:** `examples/README.md`, every game page it applies to, and then `README.md`.
- Every JSON block must be valid and complete. An event is the whole request body.
- Within a run, sequences go up by one and `occurred_at` never goes back. Renumber the ones after an event you insert.
- Each patch must fit the world before it: a new entity carries `kind`, `class` and `position`, and only an entity that
  exists is removed with `null`.
- Leave out what is unknown. Never write an empty or made-up value.
- Explain in plain words what happened and why the fields are as they are. Wrap prose at 120 characters.
- Use made-up player names and ids, never real ones.
