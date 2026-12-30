// Copyright (c) 2026 Amper Software S.R.L.

// What a server that starts with its configuration sends first.

#include "../nodex.sp"
#include "testing.sp"

public void BeforePluginStart()
{
    SPTest_GameConVar("sm_nodex_url", TEST_URL);
    SPTest_GameConVar("sm_nodex_token", TEST_TOKEN);
}

public void Test_AnnouncesTheReporterFirst()
{
    char start[256];
    FormatEx(start, sizeof(start), "{\"type\": \"reporter_started\", \"id\": \"%s:1\", \"occurred_at\": \"2025-01-01T00:00:00Z\", \"payload\": {\"reporter\": {\"name\": \"nodex-sourcemod\", \"version\": \"%s\"}, \"game\": \"%s\", \"produces\": [\"reporter_started\", ", g_sRun, PLUGIN_VERSION, g_Game.id);
    AssertBodyContains(0, start);
    AssertBodyContains(0, "\"players\": []}}");

    char shared[][] = { "map_started", "map_ended", "player_joined", "player_left", "team_changed", "player_spawned", "chat_message" };
    char type[64];
    for (int i = 0; i < sizeof(shared); i++)
    {
        FormatEx(type, sizeof(type), "\"%s\"", shared[i]);
        AssertBodyContains(0, type);
    }
}

public void Test_DeclaresOnlyWhatTheGameProduces()
{
    if (StrEqual(g_Game.id, "tf"))
    {
        AssertBodyContains(0, "\"tf:uber_deployed\"");
        AssertBodyContains(0, "\"world\"");
        return;
    }

    AssertBodyLacks(0, "\"tf:");
    if (g_Game.completePlayer != INVALID_FUNCTION)
    {
        AssertBodyContains(0, "\"world\"");
        AssertBodyContains(0, "\"round_started\"");
        AssertBodyContains(0, "\"kill\"");
        AssertBodyContains(0, "\"player_inventory\"");
        return;
    }

    AssertBodyLacks(0, "\"world\"");
    AssertBodyLacks(0, "\"round_started\"");
}

public void Test_ReportsTheFirstMapNext()
{
    Respond(204);

    char start[128];
    FormatEx(start, sizeof(start), "\"id\": \"%s:2\"", g_sRun);
    AssertBodyContains(1, start);
    AssertEvent(1, "map_started", "{\"map\": \"itemtest\"}");
}

public void Test_KeepsNoWorldInAGameWithoutAnAdapter()
{
    if (g_Game.completePlayer != INVALID_FUNCTION)
    {
        SPTest_Skip("this game has an adapter");
    }

    SPTest_Advance(2.0);
    SPTest_AssertEquals(-1, RIPExtFake_FindRequest("PUT", TEST_URL... "/v1/world"));
}
