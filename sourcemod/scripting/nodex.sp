// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Nodex: reports what happens in the game, and what is on the map, to the Nodex agent running the server.
 *
 * This file only wires the parts together:
 *   nodex/json.sp        building JSON
 *   nodex/client.sp      sends events to the agent, in order and with retries
 *   nodex/events.sp      the envelope around every event
 *   nodex/rounds.sp      the count of rounds
 *   nodex/players.sp     joins, leaves, teams and spawns
 *   nodex/chat.sp        chat
 *   nodex/weapons.sp     how games built like Counter-Strike keep weapons
 *   nodex/inventory.sp   what players hold
 *   nodex/world.sp       the live world
 *   nodex/world_sync.sp  sends the live world to the agent
 *   nodex/objectives.sp  control points and captures
 *   nodex/games.sp       picks the adapter of the running game, in nodex/games/
 */

#include <sourcemod>
#include <sdktools>
#include <ripext>

#pragma semicolon 1
#pragma newdecls required
// Game events can fire inside one another, each with JSON and text buffers of its own.
#pragma dynamic 32768

#define PLUGIN_VERSION "0.1.0"

#include "nodex/games.sp"
#include "nodex/json.sp"
#include "nodex/client.sp"
#include "nodex/events.sp"
#include "nodex/rounds.sp"
#include "nodex/players.sp"
#include "nodex/chat.sp"
#include "nodex/weapons.sp"
#include "nodex/inventory.sp"
#include "nodex/world.sp"
#include "nodex/world_sync.sp"
#include "nodex/objectives.sp"
#include "nodex/games/tf.sp"
#include "nodex/games/cs.sp"
#include "nodex/games/dod.sp"
#include "nodex/games/l4d.sp"

public Plugin myinfo =
{
    name        = "Nodex",
    author      = "Amper Software S.R.L.",
    description = "Reports game events and the live world to the Nodex agent",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/ampersoftware/nodex-plugins"
};

// Whether the plugin was loaded in the middle of a map, whose start is not to be reported.
bool g_bLoadedLate;

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int maxlen)
{
    g_bLoadedLate = late;
    return APLRes_Success;
}

public void OnPluginStart()
{
    CreateConVar("sm_nodex_version", PLUGIN_VERSION, "Nodex plugin version", FCVAR_NOTIFY | FCVAR_DONTRECORD);

    Nodex_ClientStart();
    Nodex_EventsStart();

    Nodex_Produce("reporter_started");
    Nodex_Produce("map_started");
    Nodex_Produce("map_ended");

    Nodex_WorldStart();
    Nodex_SelectGame();
    Nodex_PlayersStart();
    Nodex_ChatStart();
    Nodex_InventoryStart();
    Nodex_WorldSyncStart();

    // The agent creates the file, so SourceMod is not asked to.
    AutoExecConfig(false, "nodex");

    Nodex_SendReporterStarted();
}

public void OnPluginEnd()
{
    Nodex_RoundsSave();
}

public void OnMapStart()
{
    GetCurrentMap(g_sMap, sizeof(g_sMap));

    if (g_bLoadedLate)
    {
        g_bLoadedLate = false;
        Nodex_RoundsRestore();
    }
    else
    {
        Nodex_RoundsMapStart();

        JSONObject payload = new JSONObject();
        payload.SetString("map", g_sMap);

        char mode[32];
        Nodex_GetMode(mode, sizeof(mode));
        Nodex_SetNonEmptyString(payload, "mode", mode);
        Nodex_SendEvent("map_started", payload);
    }

    Nodex_WorldMapStart();
}

public void OnMapEnd()
{
    Nodex_WorldMapEnd();
    Nodex_FinishRound();

    if (g_sMap[0] == '\0')
    {
        return;
    }

    JSONObject payload = new JSONObject();
    payload.SetString("map", g_sMap);

    // Cleared after it is sent, so that the event carries its own map.
    Nodex_SendEvent("map_ended", payload);
    g_sMap[0]    = '\0';
    g_bRoundOpen = false;
}

public void OnConfigsExecuted()
{
    Nodex_ClientConfigsExecuted();
}
