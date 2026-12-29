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
