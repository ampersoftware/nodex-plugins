// Copyright (c) 2026 Amper Software S.R.L.

// The envelope of events, and the maps they happen on.

#include "../nodex.sp"
#include "testing.sp"

public void Test_DoesNotReportTheMapStartingOnAReload()
{
    Configure();
    LoadLate();

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
    SPTest_AssertStrEquals("itemtest", g_sMap);
}

public void Test_GivesEveryEventAnIdATimeAndAContext()
{
    Configure();
    g_iSequence = 0;
    ConnectPlayer("Alice", 1);

    char expected[256];
    FormatEx(expected, sizeof(expected), "{\"type\": \"player_joined\", \"id\": \"%s:1\", \"occurred_at\": \"2025-01-01T00:00:0", g_sRun);
    AssertBodyContains(0, expected);
    AssertBodyContains(0, "Z\", \"context\": {\"map\": \"itemtest\"}, \"payload\": {");
    SPTest_AssertEquals(16, strlen(g_sRun), "length of the run");
}

public void Test_RetriesWithTheSameBody()
{
    Configure();
    ConnectPlayer("Alice", 1);

    // Another time, map and round by the time of the retry.
    SPTest_StartMap("ctf_2fort");
    Respond(503);
    SPTest_Advance(5.0);

    char first[1024], second[1024];
    RIPExtFake_GetRequestBody(0, first, sizeof(first));
    RIPExtFake_GetRequestBody(1, second, sizeof(second));
    SPTest_AssertStrEquals(first, second);
}

public void Test_ReportsMapsWithTheirOwnContext()
{
    Configure();
    SPTest_StartMap("ctf_2fort");
    Drain();

    AssertEvent(0, "map_ended", "{\"map\": \"itemtest\"}");
    AssertBodyContains(0, "\"context\": {\"map\": \"itemtest\"}");
    AssertEvent(1, "map_started", "{\"map\": \"ctf_2fort\"}");
    AssertBodyContains(1, "\"context\": {\"map\": \"ctf_2fort\"}");
}

public void Test_FormatsTimes()
{
    int  times[]      = { 1735689599, 1735689600, 1709164800, 1709251200, 1798567451, 2147483647 };
    char expected[][] = { "2024-12-31T23:59:59Z", "2025-01-01T00:00:00Z", "2024-02-29T00:00:00Z", "2024-03-01T00:00:00Z", "2026-12-29T18:04:11Z", "2038-01-19T03:14:07Z" };

    char time[32];
    for (int i = 0; i < sizeof(times); i++)
    {
        Nodex_FormatTime(times[i], time, sizeof(time));
        SPTest_AssertStrEquals(expected[i], time);
    }
}

public void Test_DoesNotDeclareWhatAMissingGameEventWouldSend()
{
    SPTest_StubNative("HookEventEx", false);

    Nodex_HookGameEvent("no_such_event", Nodex_OnPlayerSpawn, "test:first", "test:second");

    SPTest_AssertOutputContains("L [ERROR] the game has no no_such_event event, what depends on it is not reported");
    SPTest_AssertEquals(-1, g_hProduces.FindString("test:first"));
    SPTest_AssertEquals(-1, g_hProduces.FindString("test:second"));
}

public void Test_DeclaresATypeOnce()
{
    int count = g_hProduces.Length;
    Nodex_Produce("test:type");
    Nodex_Produce("test:type");

    SPTest_AssertEquals(count + 1, g_hProduces.Length);
}

public void Test_ReportsTheEndOfAMapOnce()
{
    Configure();
    OnMapEnd();
    OnMapEnd();
    Drain();

    SPTest_AssertEquals(1, CountEvents("map_ended"));
}

public void Test_LeavesOutTheContextBetweenTwoMaps()
{
    Configure();
    OnMapEnd();
    ConnectPlayer("Alice", 1);
    Drain();

    AssertPlayerBody(1, "player_joined", "Alice", 1);
    AssertBodyLacks(1, "\"context\"");
}
