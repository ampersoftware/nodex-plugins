// Copyright (c) 2026 Amper Software S.R.L.

/**
 * The envelope every event is sent in: its id, when it happened and the map and round it happened in.
 *
 * It is filled in when the event happens, not when it is sent, so a retry sends exactly the same body. Code that hooks
 * the game builds only the payload.
 */

#if defined _nodex_events_included
    #endinput
#endif
#define _nodex_events_included

// This run of the plugin: 16 random hexadecimal characters. It is never restored after a reload, since a sequence that
// was behind would reuse ids and the agent would drop the events as duplicates.
char      g_sRun[17];
int       g_iSequence;

// The map being played, empty between two maps.
char      g_sMap[PLATFORM_MAX_PATH];

// The event types this plugin can send in this game, for reporter_started.
ArrayList g_hProduces;

/**
 * Starts a new run. Call from OnPluginStart, before anything calls Nodex_Produce.
 */
void Nodex_EventsStart()
{
    FormatEx(g_sRun, sizeof(g_sRun), "%08x%08x", GetURandomInt(), GetURandomInt());
    g_iSequence = 0;
    g_hProduces = new ArrayList(ByteCountToCells(64));
}

/**
 * Declares that the plugin can send events of type in this game.
 */
void Nodex_Produce(const char[] type)
{
    if (g_hProduces.FindString(type) == -1)
    {
        g_hProduces.PushString(type);
    }
}

/**
 * Hooks a game event and declares the event types its callback sends (type2 is optional). Declares nothing when the
 * game has no such event.
 */
void Nodex_HookGameEvent(const char[] name, EventHook callback, const char[] type = "", const char[] type2 = "")
{
    if (!HookEventEx(name, callback))
    {
        LogError("the game has no %s event, what depends on it is not reported", name);
        return;
    }

    if (type[0] != '\0')
    {
        Nodex_Produce(type);
    }
    if (type2[0] != '\0')
    {
        Nodex_Produce(type2);
    }
}

/**
 * Hooks a game event whose callback sends an event type only the running game has, by its name without the game. For
 * adapters of several games.
 */
void Nodex_HookGameSpecificEvent(const char[] name, EventHook callback, const char[] typeName)
{
    char type[64];
    Nodex_GameType(typeName, type, sizeof(type));
    Nodex_HookGameEvent(name, callback, type);
}

/**
 * Reports an event of a type only the running game has, by its name without the game, taking ownership of payload.
 */
void Nodex_SendGameSpecificEvent(const char[] typeName, JSONObject payload)
{
    char type[64];
    Nodex_GameType(typeName, type, sizeof(type));
    Nodex_SendEvent(type, payload);
}

/**
 * Writes the name of an event type only the running game has, such as "csgo:bomb_planted".
 */
void Nodex_GameType(const char[] name, char[] type, int maxlen)
{
    FormatEx(type, maxlen, "%s:%s", g_Game.id, name);
}

/**
 * Reports the event of type with payload, taking ownership of payload.
 */
void Nodex_SendEvent(const char[] type, JSONObject payload)
{
    char id[40];
    FormatEx(id, sizeof(id), "%s:%d", g_sRun, ++g_iSequence);

    char occurredAt[32];
    Nodex_FormatTime(GetTime(), occurredAt, sizeof(occurredAt));

    JSONObject body = new JSONObject();
    body.SetString("type", type);
    body.SetString("id", id);
    body.SetString("occurred_at", occurredAt);

    if (g_sMap[0] != '\0')
    {
        JSONObject context = new JSONObject();
        context.SetString("map", g_sMap);

        int round = Nodex_CurrentRound();
        if (round != 0)
        {
            context.SetInt("round", round);
        }

        Nodex_SetOwned(body, "context", context);
    }

    Nodex_SetOwned(body, "payload", payload);

    char label[80];
    FormatEx(label, sizeof(label), "%s event", type);

    Nodex_Post("/v1/events", body, label);
}

/**
 * Announces this run: what the plugin can send, and who is already playing. Must be the first event of the run.
 */
void Nodex_SendReporterStarted()
{
    JSONObject payload  = new JSONObject();

    JSONObject reporter = new JSONObject();
    reporter.SetString("name", "nodex-sourcemod");
    reporter.SetString("version", PLUGIN_VERSION);
    Nodex_SetOwned(payload, "reporter", reporter);

    payload.SetString("game", g_Game.id);

    JSONArray produces = new JSONArray();
    char      type[64];
    for (int i = 0; i < g_hProduces.Length; i++)
    {
        g_hProduces.GetString(i, type, sizeof(type));
        produces.PushString(type);
    }
    Nodex_SetOwned(payload, "produces", produces);

    JSONArray players = new JSONArray();
    for (int client = 1; client <= MaxClients; client++)
    {
        if (Nodex_IsReported(client))
        {
            Nodex_PushOwned(players, Nodex_PlayerActor(client, false));
        }
    }
    Nodex_SetOwned(payload, "players", players);

    Nodex_SendEvent("reporter_started", payload);
}

/**
 * Writes time as RFC 3339 in UTC. FormatTime can't be used, since it writes the server's local time.
 */
void Nodex_FormatTime(int time, char[] buffer, int maxlen)
{
    int days    = time / 86400;
    int seconds = time % 86400;

    // Days since 1 March 2000, which puts the leap day at the end of a year, and of a cycle of 4 and 100 years.
    days -= 11017;

    int centuries = days / 36524;
    if (centuries > 3)
    {
        centuries = 3;
    }
    days -= centuries * 36524;

    int fours = days / 1461;
    days -= fours * 1461;

    int years = days / 365;
    if (years > 3)
    {
        years = 3;
    }
    days -= years * 365;

    int monthFromMarch = (5 * days + 2) / 153;
    int day            = days - (153 * monthFromMarch + 2) / 5 + 1;
    int month          = monthFromMarch < 10 ? monthFromMarch + 3 : monthFromMarch - 9;
    int year           = 2000 + centuries * 100 + fours * 4 + years + (month <= 2 ? 1 : 0);

    FormatEx(buffer, maxlen, "%04d-%02d-%02dT%02d:%02d:%02dZ", year, month, day, seconds / 3600, seconds / 60 % 60, seconds % 60);
}
