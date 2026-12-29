// Copyright (c) 2026 Amper Software S.R.L.

// Joins, leaves, teams and spawns.

#include "../nodex.sp"
#include "testing.sp"

public void Test_ReportsAPlayerJoining()
{
    Configure();

    ConnectPlayer("Alice", 1);

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
    AssertPlayerBody(0, "player_joined", "Alice", 1);
}

public void Test_NeverReportsBots()
{
    Configure();

    int bot = SPTest_ConnectClient("Bot", ClientKind_Bot);
    Say(bot, "hello");
    FirePlayerDisconnect(GetClientUserId(bot), "Bot");

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

public void Test_ReportsAJoinOnlyOnceAcrossMapChanges()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    // The game runs OnClientPostAdminCheck again for every player carried into the next map.
    SPTest_StartMap("ctf_2fort");
    OnClientPostAdminCheck(client);
    Drain();

    SPTest_AssertEquals(1, CountEvents("player_joined"));
}

public void Test_ReportsANewPlayerInTheSlotOfOneWhoLeft()
{
    Configure();
    int alice = ConnectPlayer("Alice", 1);
    SPTest_DisconnectClient(alice);
    Respond(204);

    int bob = ConnectPlayer("Bob", 2);

    SPTest_AssertEquals(alice, bob, "Bob takes Alice's slot");
    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Bob", 2);
}

bool Fake_GetClientAuthIdUnvalidated(int client, AuthIdType authType, char[] auth, int maxlen, bool validate)
{
    if (validate)
    {
        return false;
    }

    return strcopy(auth, maxlen, "76561197960265729") > 0;
}

public void Test_LeavesOutTheIdUntilSteamValidatesThePlayer()
{
    Configure();
    SPTest_MockNative("GetClientAuthId", Fake_GetClientAuthIdUnvalidated);

    ConnectPlayer("Alice", 1);

    AssertEvent(0, "player_joined", "{\"player\": {\"name\": \"Alice\"}}");
}

public void Test_EscapesQuotesInNames()
{
    Configure();

    ConnectPlayer("Al \"the pal\"", 1);

    AssertPlayerBody(0, "player_joined", "Al \\\"the pal\\\"", 1);
}

public void Test_ReportsAPlayerLeaving()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ReportsTheNameFromTheDisconnectEvent()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice Renamed");

    AssertPlayerBody(1, "player_left", "Alice Renamed", 1);
}

public void Test_KeepsTheJoinNameWhenTheDisconnectEventHasNone()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "");

    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ReportsWhyAPlayerLeft()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice", "Disconnect by user.");

    AssertEvent(1, "player_left", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"reason\": \"Disconnect by user.\"}");
}

public void Test_TrimsTheReasonAPlayerLeft()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice", "timed out\n");

    AssertBodyContains(1, "\"reason\": \"timed out\"}");
}

public void Test_LeavesOutABlankReason()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice", "   ");

    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ReportsALeaveOnlyOnce()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    int userId = GetClientUserId(client);
    Respond(204);

    FirePlayerDisconnect(userId, "Alice");
    Respond(204);
    FirePlayerDisconnect(userId, "Alice");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
}

public void Test_IgnoresTheLeaveOfAPlayerWhoseJoinWasNotReported()
{
    Configure();

    FirePlayerDisconnect(42, "Stranger");

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

public void Test_ReportsTheLeaveOfAPlayerWhoLeftDuringAMapChange()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    int userId = GetClientUserId(client);
    Respond(204);

    // During a map change the client disconnects without the game event, which follows when the player is gone for
    // good.
    SPTest_DisconnectClient(client);
    SPTest_StartMap("ctf_2fort");
    FirePlayerDisconnect(userId, "Alice");
    Drain();

    // After map_ended and map_started.
    SPTest_AssertEquals(4, RIPExtFake_RequestCount());
    AssertPlayerBody(3, "player_left", "Alice", 1);
}

public void Test_ForgetsAPlayerAfterTheirLeave()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    FirePlayerDisconnect(GetClientUserId(client), "Alice");

    SPTest_AssertEquals(0, g_iUserId[client], "userid of the slot");
    SPTest_AssertStrEquals("", g_sName[client], "name of the slot");
    SPTest_AssertStrEquals("", g_sId[client], "id of the slot");
}

public void Test_RemembersThePlayersInGameOnAReloadWithoutReportingThem()
{
    int client = ConnectPlayer("Alice", 1);
    int bot    = SPTest_ConnectClient("Bot", ClientKind_Bot);

    // A reload: the plugin starts again with the players already in game.
    for (int slot = 1; slot <= MaxClients; slot++)
    {
        Nodex_ForgetPlayer(slot);
    }
    Configure();
    Nodex_PlayersStart();
    Nodex_SendReporterStarted();

    SPTest_AssertEquals(GetClientUserId(client), g_iUserId[client], "Alice is remembered");
    SPTest_AssertEquals(0, g_iUserId[bot], "the bot is not");
    SPTest_AssertEquals(1, RIPExtFake_RequestCount(), "no join is reported");
    AssertBodyContains(0, "\"players\": [{\"id\": \"76561197960265729\", \"name\": \"Alice\"}]");
}

void FirePlayerTeam(int client, int team, int previous, bool disconnect = false)
{
    Event event = CreateEvent("player_team");
    event.SetInt("userid", GetClientUserId(client));
    event.SetInt("team", team);
    event.SetInt("oldteam", previous);
    event.SetBool("disconnect", disconnect);
    event.Fire();
}

public void Test_ReportsATeamChange()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerTeam(client, 2, 0);
    Respond(204);
    FirePlayerTeam(client, 3, 2);

    AssertEvent(1, "team_changed", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\", \"team\": \"2\"}, \"team\": \"2\"}");
    AssertEvent(2, "team_changed", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\", \"team\": \"3\"}, \"team\": \"3\", \"previous\": \"2\"}");
}

public void Test_IgnoresTeamChangesOfBotsAndOfPlayersLeaving()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    int bot    = SPTest_ConnectClient("Bot", ClientKind_Bot);
    Respond(204);

    FirePlayerTeam(bot, 2, 0);
    FirePlayerTeam(client, 0, 2, true);

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_ReportsTheTeamOfAPlayerWhoLeftDuringAMapChange()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    int userId = GetClientUserId(client);
    FirePlayerTeam(client, 3, 0);
    SPTest_DisconnectClient(client);
    FirePlayerDisconnect(userId, "Alice");
    Drain();

    AssertBodyContains(-1, "\"name\": \"Alice\", \"team\": \"3\"}");
}

public void Test_IgnoresATeamChangeToTheSameTeam()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerTeam(client, 2, 2);

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

void FirePlayerSpawn(int userId)
{
    Event event = CreateEvent("player_spawn");
    event.SetInt("userid", userId);
    event.Fire();
}

public void Test_ReportsASpawnInAGameThatAddsNothingToIt()
{
    Configure();
    g_Game.spawned = INVALID_FUNCTION;
    int client     = ConnectPlayer("Alice", 1);
    ChangeClientTeam(client, 2);
    Respond(204);

    FirePlayerSpawn(GetClientUserId(client));

    AssertEvent(1, "player_spawned", "{\"player\": " ... ALICE... "}");
}

public void Test_IgnoresSpawnsOfThoseWhoDoNotPlay()
{
    Configure();
    g_Game.spawned = INVALID_FUNCTION;

    FirePlayerSpawn(42);
    FirePlayerSpawn(GetClientUserId(SPTest_ConnectClient("SourceTV", ClientKind_SourceTV)));

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}
