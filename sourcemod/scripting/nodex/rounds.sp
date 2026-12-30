// Copyright (c) 2026 Amper Software S.R.L.

/**
 * The count of a map's rounds. The game's adapter says when a round starts and ends, this file numbers and reports it.
 *
 * The count survives a plugin reload in a hidden cvar, which SourceMod keeps when the plugin unloads and which is gone
 * when the server restarts. When it can't be trusted, rounds are left out until the next map: a missing round is better
 * than two rounds mixed under one number.
 */

#if defined _nodex_rounds_included
    #endinput
#endif
#define _nodex_rounds_included

// How long after the plugin unloaded its round count is still trusted.
#define NODEX_ROUND_RESTORE_SECONDS 5

// The two teams that play, in every Source game with an adapter. Below them are spectators and players without a team.
#define NODEX_TEAM_FIRST            2
#define NODEX_TEAM_LAST             3

// The number of the current round, or of the last one when none is being played.
int    g_iRound;
bool   g_bRoundOpen;
bool   g_bRoundsKnown;

// The end of the round, between Nodex_DecideRound and the next frame.
bool   g_bRoundDecided;
int    g_iRoundWinner;
char   g_sRoundReason[64];

ConVar g_cvSavedRound;

/**
 * Declares that the game has rounds. Call from the start of its adapter.
 */
void Nodex_RoundsStart()
{
    g_cvSavedRound = CreateConVar("sm_nodex_saved_round", "", "Nodex's count of the rounds, kept while the plugin reloads.", FCVAR_PROTECTED | FCVAR_DONTRECORD);

    Nodex_Produce("round_started");
    Nodex_Produce("round_ended");
}

/**
 * Starts counting on a new map.
 */
void Nodex_RoundsMapStart()
{
    g_iRound        = 0;
    g_bRoundOpen    = false;
    g_bRoundDecided = false;
    g_bRoundsKnown  = true;
}

/**
 * Returns the number of the round being played, or 0 when none is or its number is not known.
 */
int Nodex_CurrentRound()
{
    return g_bRoundOpen ? g_iRound : 0;
}

/**
 * Saves the count for the plugin that is loaded next. Call from OnPluginEnd.
 */
void Nodex_RoundsSave()
{
    if (g_cvSavedRound == null || !g_bRoundsKnown || g_sMap[0] == '\0')
    {
        return;
    }

    char saved[PLATFORM_MAX_PATH + 48];
    FormatEx(saved, sizeof(saved), "%d %d %d %s", GetTime(), g_iRound, g_bRoundOpen, g_sMap);
    g_cvSavedRound.SetString(saved);
}

/**
 * Restores the count after the plugin was loaded in the middle of a map.
 */
void Nodex_RoundsRestore()
{
    // Null in a game without rounds.
    if (g_cvSavedRound == null)
    {
        return;
    }

    char saved[PLATFORM_MAX_PATH + 48];
    g_cvSavedRound.GetString(saved, sizeof(saved));
    g_cvSavedRound.SetString("");

    char part[16];
    int  values[3];
    int  position;
    for (int i = 0; i < sizeof(values); i++)
    {
        int next = BreakString(saved[position], part, sizeof(part));
        if (next == -1)
        {
            return;
        }

        values[i] = StringToInt(part);
        position += next;
    }

    if (GetTime() - values[0] > NODEX_ROUND_RESTORE_SECONDS || !StrEqual(saved[position], g_sMap))
    {
        return;
    }

    g_iRound       = values[1];
    g_bRoundOpen   = values[2] != 0;
    g_bRoundsKnown = true;
}

/**
 * Reports that a round went live. attributes is optional, and owned by this function.
 */
void Nodex_StartRound(JSONObject attributes = null)
{
    if (!g_bRoundsKnown)
    {
        delete attributes;
        return;
    }

    Nodex_FinishRound();

    // The game started over without deciding the round, such as after mp_restartgame.
    if (g_bRoundOpen)
    {
        Nodex_EndRound(0, "restarted");
    }

    g_iRound++;
    g_bRoundOpen       = true;

    JSONObject payload = new JSONObject();
    payload.SetInt("round", g_iRound);
    Nodex_SetOwned(payload, "attributes", attributes);
    Nodex_SendEvent("round_started", payload);
}

/**
 * Reports that the round was decided, unless none is being played. winner is a team, 0 for nobody. reason can be empty.
 * scores (by team id, after the round) and attributes are optional, and owned by this function.
 */
void Nodex_EndRound(int winner, const char[] reason, JSONObject scores = null, JSONObject attributes = null)
{
    if (!g_bRoundOpen)
    {
        delete scores;
        delete attributes;
        return;
    }

    JSONObject payload = new JSONObject();
    payload.SetInt("round", g_iRound);

    if (winner != 0)
    {
        Nodex_SetId(payload, "winner", winner);
    }
    if (reason[0] != '\0')
    {
        payload.SetString("reason", reason);
    }

    Nodex_SetOwned(payload, "scores", scores);
    Nodex_SetOwned(payload, "attributes", attributes);

    // Closed after it is sent, so that the event carries its own round.
    Nodex_SendEvent("round_ended", payload);
    g_bRoundOpen    = false;
    g_bRoundDecided = false;
}

/**
 * Ends the round in the next frame, unless none is being played. For games that say in several events how a round ended, or
 * may count its score only after the event: of several calls, the first winner and the first reason count. winner is 0 for
 * nobody, and reason can be empty.
 */
void Nodex_DecideRound(int winner, const char[] reason)
{
    if (!g_bRoundOpen)
    {
        return;
    }

    if (!g_bRoundDecided)
    {
        g_bRoundDecided   = true;
        g_iRoundWinner    = 0;
        g_sRoundReason[0] = '\0';
        RequestFrame(Nodex_OnRoundDecided, g_iRound);
    }

    if (g_iRoundWinner == 0)
    {
        g_iRoundWinner = winner;
    }
    if (g_sRoundReason[0] == '\0')
    {
        strcopy(g_sRoundReason, sizeof(g_sRoundReason), reason);
    }
}

public void Nodex_OnRoundDecided(any round)
{
    if (round == g_iRound)
    {
        Nodex_FinishRound();
    }
}

/**
 * Reports the end of a round that was decided, without waiting for the next frame.
 */
void Nodex_FinishRound()
{
    if (!g_bRoundDecided)
    {
        return;
    }

    JSONObject scores;
    if (g_Game.score != INVALID_FUNCTION)
    {
        scores = new JSONObject();
        for (int team = NODEX_TEAM_FIRST; team <= NODEX_TEAM_LAST; team++)
        {
            int score;
            Call_StartFunction(null, g_Game.score);
            Call_PushCell(team);
            Call_Finish(score);

            char id[4];
            IntToString(team, id, sizeof(id));
            scores.SetInt(id, score);
        }
    }

    Nodex_EndRound(g_iRoundWinner, g_sRoundReason, scores);
}

/**
 * Sets key of into to value, taking ownership of value. Does nothing when value is null.
 */
void Nodex_SetOwned(JSONObject into, const char[] key, JSON value)
{
    if (value != null)
    {
        into.Set(key, value);
        delete value;
    }
}

/**
 * Sets key of into to an id. Ids are always strings, also when they are numbers.
 */
void Nodex_SetId(JSONObject into, const char[] key, int id)
{
    char text[16];
    IntToString(id, text, sizeof(text));
    into.SetString(key, text);
}
