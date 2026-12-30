// Copyright (c) 2026 Amper Software S.R.L.

/**
 * What differs per game. Everything games share is in the other files, and calls the adapter of the running game through
 * g_Game. To add a game, write nodex/games/<game>.sp and list it in Nodex_SelectGame.
 */

#if defined _nodex_games_included
    #endinput
#endif
#define _nodex_games_included

// Writes how the map is played, by the game's own name such as "mvm", or nothing.
typedef NodexGameMode    = function void(char[] mode, int maxlen);
// Adds what the game knows of a player who spawned. Returns false when the spawn is not worth reporting.
typedef NodexGameSpawned = function bool(int client, JSONObject attributes);
// Adds everything client holds to items. An unchanged inventory must give the same items in the same order. Returns false
// for a player who can't hold anything, such as a zombie.
typedef NodexGameItems   = function bool(int client, JSONArray items);
// Adds the teams and the round to the world, with Nodex_AddWorldTeam and Nodex_SetWorldRound.
typedef NodexGameWorld   = function void();
// Returns the score of team, for the end of a round.
typedef NodexGameScore   = function int(int team);
// Completes a player of the world, whose shared fields are set. Returns false to leave them out.
typedef NodexGamePlayer  = function bool(int client, any[] entity);

// Every callback is optional: INVALID_FUNCTION when the game has none.
enum struct NodexGame
{
    // The game's short name in the protocol, which is its folder.
    char             id[32];
    NodexGameMode    mode;
    NodexGameSpawned spawned;
    NodexGameItems   listItems;
    NodexGameWorld   readWorld;
    NodexGameScore   score;
    // Without it, the plugin keeps no live world.
    NodexGamePlayer  completePlayer;
}

NodexGame g_Game;

/**
 * Finds the running game and starts its adapter, which sets its callbacks in g_Game and hooks its events. A game without
 * one reports what every Source game has: maps, players and chat.
 */
void Nodex_SelectGame()
{
    GetGameFolderName(g_Game.id, sizeof(g_Game.id));
    g_Game.mode           = INVALID_FUNCTION;
    g_Game.spawned        = INVALID_FUNCTION;
    g_Game.listItems      = INVALID_FUNCTION;
    g_Game.readWorld      = INVALID_FUNCTION;
    g_Game.score          = INVALID_FUNCTION;
    g_Game.completePlayer = INVALID_FUNCTION;

    if (StrEqual(g_Game.id, "tf"))
    {
        Nodex_TfStart();
    }
    else if (StrEqual(g_Game.id, "cstrike") || StrEqual(g_Game.id, "csgo"))
    {
        Nodex_CsStart();
    }
    else if (StrEqual(g_Game.id, "dod"))
    {
        Nodex_DodStart();
    }
    else if (StrEqual(g_Game.id, "left4dead") || StrEqual(g_Game.id, "left4dead2"))
    {
        Nodex_L4dStart();
    }
}

/**
 * Writes the mode the map is played in, or nothing in a game without modes.
 */
void Nodex_GetMode(char[] mode, int maxlen)
{
    mode[0] = '\0';

    if (g_Game.mode != INVALID_FUNCTION)
    {
        Call_StartFunction(null, g_Game.mode);
        Call_PushStringEx(mode, maxlen, SM_PARAM_STRING_UTF8, SM_PARAM_COPYBACK);
        Call_PushCell(maxlen);
        Call_Finish();
    }
}
