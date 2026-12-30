// Copyright (c) 2026 Amper Software S.R.L.

// The live world: what is sent and when. Runs on Team Fortress 2's world.

#include "../nodex.sp"
#include "testing.sp"

public void Test_SendsTheWholeWorldFirst()
{
    StartWorld();
    float position[3] = { 120.4, -870.0, 64.0 };
    SetEntPropVector(g_iAlice, Prop_Data, "m_vecAbsOrigin", position);
    SetEntPropVector(g_iAlice, Prop_Send, "m_vecOrigin", position);
    g_flFakeYaw[g_iAlice] = -90.0;
    SetAlive(g_iAlice, 175);
    SetAlive(g_iBob, 0);
    g_iFakePlayerResource = SPTest_CreateEntity("tf_player_manager");
    SetEntProp(g_iFakePlayerResource, Prop_Send, "m_iMaxHealth", 200, _, g_iAlice);
    g_iFakeScores[2] = 2;

    SPTest_AssertEquals(1, Tick());
    AssertWorld("PUT", "{\"map\": \"itemtest\", \"teams\": {\"2\": {\"name\": \"RED\", \"color\": \"#b8383b\", \"score\": 2}, \"3\": {\"name\": \"BLU\", \"color\": \"#5885a2\", \"score\": 0}}, \"round\": {\"number\": 1, \"state\": \"running\"}, \"entities\": {\"-2147483647\": {\"kind\": \"player\", \"class\": \"player\", \"team\": \"2\", \"position\": [120, -870, 64], \"yaw\": 270, \"alive\": true, \"health\": 175, \"max_health\": 200, \"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"attributes\": {\"class\": \"soldier\"}}, \"-2147483646\": {\"kind\": \"player\", \"class\": \"player\", \"team\": \"3\", \"position\": [0, 0, 0], \"yaw\": 0, \"alive\": false, \"health\": 0, \"player\": {\"id\": \"76561197960265730\", \"name\": \"Bob\"}, \"attributes\": {\"class\": \"engineer\"}}}}");
}

public void Test_SendsOnlyWhatChanged()
{
    StartWorld();
    SetAlive(g_iAlice, 175);
    Tick();
    SPTest_AssertEquals(0, Tick(), "one request at a time");
    Drain();
    SPTest_AssertEquals(0, Tick(), "nothing changed");

    SetAlive(g_iAlice, 90);
    SPTest_AssertEquals(1, Tick());
    AssertWorld("PATCH", "{\"entities\": {\"-2147483647\": {\"health\": 90}}}");
    Drain();

    g_iFakeScores[3] = 1;
    g_hFakeGameRules.SetValue("m_iRoundState", 5);
    Tick();
    AssertWorld("PATCH", "{\"teams\": {\"3\": {\"score\": 1}}, \"round\": {\"state\": \"ended\"}}");
}

public void Test_AddsAndRemovesEntities()
{
    StartWorld();
    Tick();
    Drain();

    int   rocket      = SPTest_CreateEntity("tf_projectile_rocket");
    float position[3] = { 10.0, 20.0, 30.0 };
    float angles[3]   = { 0.0, 78.0, 0.0 };
    SetEntPropVector(rocket, Prop_Data, "m_vecAbsOrigin", position);
    SetEntPropVector(rocket, Prop_Data, "m_angAbsRotation", angles);
    SetEntProp(rocket, Prop_Data, "m_iTeamNum", 2);
    SPTest_CreateEntity("tf_ammo_pack");
    int  key = EntIndexToEntRef(rocket);
    char expected[256];

    Tick();
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": {\"kind\": \"projectile\", \"class\": \"tf_projectile_rocket\", \"team\": \"2\", \"position\": [10, 20, 30], \"yaw\": 78}}}", key);
    AssertWorld("PATCH", expected);
    Drain();

    RemoveEntity(rocket);
    Tick();
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": null}}", key);
    AssertWorld("PATCH", expected);
}

public void Test_KeepsADeadPlayerWhereTheyDied()
{
    StartWorld();
    SetAlive(g_iAlice, 100);
    Tick();
    Drain();

    SetAlive(g_iAlice, 0);
    float position[3] = { 999.0, 0.0, 0.0 };
    SetEntPropVector(g_iAlice, Prop_Data, "m_vecAbsOrigin", position);
    SetEntPropVector(g_iAlice, Prop_Send, "m_vecOrigin", position);
    Tick();
    AssertWorld("PATCH", "{\"entities\": {\"-2147483647\": {\"alive\": false, \"health\": 0}}}");
}

public void Test_SendsTheWholeWorldWhenTheAgentHasNone()
{
    StartWorld();
    SetAlive(g_iAlice, 100);
    Tick();
    Drain();
    SetAlive(g_iAlice, 90);
    Tick();
    Respond(409);
    SPTest_AssertEquals(1, Tick());
    AssertBodyContains(-1, "{\"map\": \"itemtest\", ");
}

public void Test_SendsAChangeAgainWhenThrottled()
{
    StartWorld();
    SetAlive(g_iAlice, 100);
    Tick();
    Drain();
    SetAlive(g_iAlice, 90);
    Tick();
    Respond(429);
    SPTest_AssertEquals(0, Tick(), "it waits");

    // Only the newest state is sent.
    SetAlive(g_iAlice, 80);
    SPTest_Advance(1.1);
    AssertWorld("PATCH", "{\"entities\": {\"-2147483647\": {\"health\": 80}}}");
}

public void Test_StartsOverAfterAnUnclearAnswer()
{
    StartWorld();
    Tick();
    Drain();
    SetAlive(g_iAlice, 90);
    Tick();
    Respond(0, "timed out");
    SPTest_AssertOutputContains("L [ERROR] the agent could not take the world (HTTP 0: timed out), trying again");
    SPTest_Advance(1.3);
    AssertBodyContains(-1, "{\"map\": \"itemtest\", ");
}

public void Test_GivesUpOnAnAgentThatRefusesTheWorldUntilTheNextMap()
{
    StartWorld();
    Tick();
    Respond(404);
    SPTest_AssertOutputContains("L [ERROR] the agent refused the world (HTTP 404), it is not sent until the next map");
    int sent = RIPExtFake_RequestCount();
    SPTest_Advance(5.0);
    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());

    SPTest_StartMap("ctf_2fort");
    Drain();
    Tick();
    AssertBodyContains(-1, "{\"map\": \"ctf_2fort\", ");
}

public void Test_IgnoresAnAnswerAboutTheMapBefore()
{
    StartWorld();
    Tick();
    SPTest_StartMap("ctf_2fort");
    Drain();
    Tick();
    AssertBodyContains(-1, "{\"map\": \"ctf_2fort\", ");
}

public void Test_NeverSendsTooManyEntitiesAndPlayersFirst()
{
    StartWorld();
    for (int i = 0; i < NODEX_MAX_ENTITIES + 10; i++)
    {
        SPTest_CreateEntity("tf_projectile_pipe");
    }
    int sentry = EntIndexToEntRef(SPTest_CreateEntity("obj_sentrygun"));

    Nodex_ReadWorld();

    SPTest_AssertEquals(NODEX_MAX_ENTITIES, g_Sent.entities.Length);
    SPTest_AssertEquals(EntIndexToEntRef(g_iAlice), g_Sent.entities.Get(0, 0));
    SPTest_AssertEquals(sentry, g_Sent.entities.Get(2, 0));
}

public void Test_SendsTheWholeWorldLongAfterARefusedChange()
{
    StartWorld();
    SetAlive(g_iAlice, 100);
    Tick();
    Drain();
    SetAlive(g_iAlice, 90);
    Tick();
    Respond(422);
    SPTest_AssertOutputContains("L [ERROR] the agent refused a change of the world (HTTP 422), sending all of it in 30 seconds");

    int sent = RIPExtFake_RequestCount();
    SPTest_Advance(NODEX_WORLD_REFUSED_SECONDS - 1.0);
    SPTest_AssertEquals(0, CountWorldsSince(sent), "it waits");
    SPTest_Advance(1.5);
    SPTest_AssertEquals(1, CountWorldsSince(sent));
    char method[8];
    RIPExtFake_GetRequestMethod(FindWorldSince(sent), method, sizeof(method));
    SPTest_AssertStrEquals("PUT", method);
}

// Returns the first request of the world from index start on, or -1. Players alive for long send their inventory too.
int FindWorldSince(int start)
{
    char url[512];
    for (int i = start; i < RIPExtFake_RequestCount(); i++)
    {
        RIPExtFake_GetRequestURL(i, url, sizeof(url));
        if (StrEqual(url, TEST_URL... "/v1/world"))
        {
            return i;
        }
    }

    return -1;
}

int CountWorldsSince(int start)
{
    int count;
    while ((start = FindWorldSince(start)) != -1)
    {
        start++;
        count++;
    }

    return count;
}

public void Test_WaitsLongerAfterEveryFailureUpToThirtySeconds()
{
    StartWorld();
    Tick();

    float waits[] = { 1.0, 2.0, 4.0, 8.0, 16.0, 30.0, 30.0 };
    for (int i = 0; i < sizeof(waits); i++)
    {
        int sent = RIPExtFake_RequestCount();
        Respond(503);
        SPTest_Advance(waits[i] - 0.3);
        SPTest_AssertEquals(sent, RIPExtFake_RequestCount(), "before %.0f seconds", waits[i]);
        SPTest_Advance(0.6);
        SPTest_AssertEquals(sent + 1, RIPExtFake_RequestCount(), "after %.0f seconds", waits[i]);
    }
}

public void Test_WaitsWhenTheAgentTakesNotEvenTheWholeWorld()
{
    StartWorld();
    Tick();
    Respond(409);

    SPTest_AssertOutputContains("L [ERROR] the agent could not take the world (HTTP 409), trying again");
    SPTest_AssertEquals(0, Tick(), "it waits");
    SPTest_Advance(1.1);
    AssertBodyContains(-1, "{\"map\": \"itemtest\", ");
}

public void Test_FindsTheEntitiesAlreadyThereOnAReload()
{
    StartWorld();
    int sentry = SPTest_CreateEntity("obj_sentrygun");
    LoadLate();

    SPTest_AssertEquals(1, g_hTracked.Length);
    SPTest_AssertEquals(EntIndexToEntRef(sentry), g_hTracked.Get(0, 0));

    OnEntityCreated(sentry, "obj_sentrygun");
    SPTest_AssertEquals(1, g_hTracked.Length, "tracked once");
}

public void Test_StartsOverWhenTheModeChanges()
{
    StartWorld();
    Tick();
    Drain();

    PlayMvm(1, 7);
    Tick();

    char method[8];
    RIPExtFake_GetRequestMethod(-1, method, sizeof(method));
    SPTest_AssertStrEquals("PUT", method);
    AssertBodyContains(-1, "{\"map\": \"itemtest\", \"mode\": \"mvm\", ");
    AssertBodyLacks(-1, "\"score\"");
}

public void Test_SendsNoWorldBetweenTwoMaps()
{
    StartWorld();
    OnMapEnd();
    Drain();

    SPTest_AssertEquals(0, Tick());
}

public void Test_ShowsTheRoundDecidedUntilTheNext()
{
    StartWorld();
    Nodex_StartRound();
    Nodex_EndRound(2, "");
    Drain();
    g_hFakeGameRules.SetValue("m_iRoundState", 5);
    Tick();
    AssertBodyContains(-1, "\"round\": {\"number\": 1, \"state\": \"ended\"}");
    Drain();

    g_hFakeGameRules.SetValue("m_iRoundState", TF_STATE_PREROUND);
    Tick();
    AssertWorld("PATCH", "{\"round\": {\"number\": 2, \"state\": \"setup\"}}");
}

public void Test_LeavesOutTheRoundNumberItDoesNotKnow()
{
    StartWorld();
    g_bRoundsKnown = false;
    Tick();

    AssertBodyContains(-1, "\"round\": {\"state\": \"running\"}");
}

public void Test_RoundsYawAndProgress()
{
    SPTest_AssertEquals(0, Nodex_Yaw(359.7));
    SPTest_AssertEquals(359, Nodex_Yaw(-1.0));
    SPTest_AssertEquals(0, Nodex_Yaw(-360.0));
    SPTest_AssertEquals(90, Nodex_Yaw(450.0));

    SPTest_AssertFloatEquals(0.0, Nodex_Progress(-0.5));
    SPTest_AssertFloatEquals(0.328125, Nodex_Progress(0.33));
    SPTest_AssertFloatEquals(1.0, Nodex_Progress(1.5));
}

public void Test_PrintsTheWorldOnlyAtTheSecondDebugLevel()
{
    StartWorld();
    SPTest_SetConVar("sm_nodex_debug", "1");
    SPTest_SpyNative("PrintToServer");
    Tick();
    Respond(204);
    SPTest_AssertNativeNotCalled("PrintToServer");

    SPTest_SetConVar("sm_nodex_debug", "2");
    SetAlive(g_iAlice, 50);
    Tick();
    Respond(204);
    SPTest_AssertOutputContains("[Nodex] PATCH /v1/world");
    SPTest_AssertOutputContains("[Nodex] HTTP 204 for the world");
}
