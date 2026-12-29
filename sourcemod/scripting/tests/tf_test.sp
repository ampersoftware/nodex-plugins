// Copyright (c) 2026 Amper Software S.R.L.

// Team Fortress 2: its events, and what it puts in the world.

#include "../nodex.sp"
#include "testing.sp"

void Fire(const char[] name)
{
    Event event = CreateEvent(name);
    event.Fire();
}

Event DeathEvent(int victim, int attacker, const char[] weapon)
{
    Event event = CreateEvent("player_death");
    event.SetInt("userid", GetClientUserId(victim));
    event.SetInt("attacker", attacker == 0 ? 0 : GetClientUserId(attacker));
    event.SetInt("assister", -1);
    event.SetString("weapon", weapon);
    return event;
}

public void Test_ReportsASpawnWithItsClass()
{
    Setup();
    SetAlive(g_iAlice, 200);

    Event event = CreateEvent("player_spawn");
    event.SetInt("userid", GetClientUserId(g_iAlice));
    event.Fire();

    AssertEvent(-1, "player_spawned", "{\"player\": " ... ALICE... ", \"attributes\": {\"class\": \"soldier\"}}");
}

public void Test_IgnoresSpawnsWithoutATeamAndOfRobots()
{
    Setup();
    int sent = RIPExtFake_RequestCount();

    ChangeClientTeam(g_iAlice, 0);
    Event event = CreateEvent("player_spawn");
    event.SetInt("userid", GetClientUserId(g_iAlice));
    event.Fire();

    PlayMvm(1, 7);
    event = CreateEvent("player_spawn");
    event.SetInt("userid", GetClientUserId(ConnectRobot("Scout")));
    event.Fire();

    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());
}

public void Test_ReportsAKill()
{
    Setup();
    int carol = ConnectPlayer("Carol", 3);
    ChangeClientTeam(carol, 2);
    Drain();

    Event event = DeathEvent(g_iBob, g_iAlice, "tf_projectile_rocket");
    event.SetInt("assister", GetClientUserId(carol));
    event.SetInt("crit_type", 2);
    event.SetInt("customkill", 2);
    event.Fire();

    AssertEvent(-1, "kill", "{\"attacker\": " ... ALICE... ", \"victim\": " ... BOB... ", \"assisters\": [{\"entity\": \"-2147483645\", \"class\": \"player\", \"id\": \"76561197960265731\", \"name\": \"Carol\", \"team\": \"2\"}], \"weapon\": \"tf_projectile_rocket\", \"attributes\": {\"crit\": \"full\", \"custom\": \"backstab\"}}");
}

public void Test_ReportsADeathNobodyCaused()
{
    Setup();
    DeathEvent(g_iAlice, 0, "world").Fire();

    AssertEvent(-1, "kill", "{\"victim\": " ... ALICE... ", \"weapon\": \"world\"}");
}

public void Test_IgnoresFeignedDeaths()
{
    Setup();
    int   sent  = RIPExtFake_RequestCount();
    Event event = DeathEvent(g_iBob, g_iAlice, "knife");
    event.SetInt("death_flags", TF_DEATH_FEIGNED);
    event.Fire();

    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());
}

public void Test_NamesCustomKillsAsTheGameDoes()
{
    // The first and last of tf2_stocks.inc, and one in the middle.
    SPTest_AssertStrEquals("headshot", g_sTfCustomKills[1]);
    SPTest_AssertStrEquals("telefrag", g_sTfCustomKills[16]);
    SPTest_AssertStrEquals("tauntatk_trickshot", g_sTfCustomKills[sizeof(g_sTfCustomKills) - 1]);
}

public void Test_ReportsAnUber()
{
    Setup();
    Event event = CreateEvent("player_chargedeployed");
    event.SetInt("userid", GetClientUserId(g_iAlice));
    event.Fire();
    Drain();
    AssertEvent(-1, "tf:uber_deployed", "{\"player\": " ... ALICE... "}");

    event = CreateEvent("player_chargedeployed");
    event.SetInt("userid", GetClientUserId(g_iAlice));
    event.SetInt("targetid", GetClientUserId(g_iBob));
    event.Fire();
    AssertEvent(-1, "tf:uber_deployed", "{\"player\": " ... ALICE... ", \"target\": " ... BOB... "}");
}

void FireBuilt(int type, int building)
{
    Event event = CreateEvent("player_builtobject");
    event.SetInt("userid", GetClientUserId(g_iBob));
    event.SetInt("object", type);
    event.SetInt("index", building);
    event.Fire();
}

public void Test_ReportsABuildingBuiltAndDestroyed()
{
    Setup();
    int sentry = SPTest_CreateEntity("obj_sentrygun");
    FireBuilt(2, sentry);
    Drain();

    char building[128];
    FormatEx(building, sizeof(building), "{\"entity\": \"%d\", \"class\": \"obj_sentrygun\"}", EntIndexToEntRef(sentry));

    char expected[1024];
    FormatEx(expected, sizeof(expected), "{\"player\": %s, \"building\": %s}", BOB, building);
    AssertEvent(-1, "tf:building_built", expected);

    Event event = CreateEvent("object_destroyed");
    event.SetInt("userid", GetClientUserId(g_iBob));
    event.SetInt("attacker", GetClientUserId(g_iAlice));
    event.SetInt("objecttype", 2);
    event.SetInt("index", sentry);
    event.SetString("weapon", "tf_projectile_rocket");
    event.Fire();

    FormatEx(expected, sizeof(expected), "{\"attacker\": %s, \"owner\": %s, \"building\": %s, \"weapon\": \"tf_projectile_rocket\"}", ALICE, BOB, building);
    AssertEvent(-1, "tf:building_destroyed", expected);
}

public void Test_IgnoresSappersAndBuildingsSetDownAgain()
{
    Setup();
    int sent = RIPExtFake_RequestCount();

    FireBuilt(3, SPTest_CreateEntity("obj_attachment_sapper"));
    int sentry = SPTest_CreateEntity("obj_sentrygun");
    SetEntProp(sentry, Prop_Send, "m_bCarryDeploy", 1);
    FireBuilt(2, sentry);

    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());
}

public void Test_ReportsACapturedPoint()
{
    Setup();
    SetEntProp(SPTest_CreateEntity("team_control_point"), Prop_Data, "m_iPointIndex", 0);
    int middle = SPTest_CreateEntity("team_control_point");
    SetEntProp(middle, Prop_Data, "m_iPointIndex", 1);

    // Alice's client index, as a character.
    char cappers[2];
    cappers[0]  = view_as<char>(g_iAlice);
    Event event = CreateEvent("teamplay_point_captured");
    event.SetInt("cp", 1);
    event.SetString("cpname", "the Middle Point");
    event.SetInt("team", 2);
    event.SetString("cappers", cappers);
    event.Fire();

    char expected[1024];
    FormatEx(expected, sizeof(expected), "{\"objective\": \"%d\", \"name\": \"the Middle Point\", \"team\": \"2\", \"players\": [%s]}", EntIndexToEntRef(middle), ALICE);
    AssertEvent(-1, "objective_captured", expected);
}

public void Test_ReportsACapturedFlag()
{
    Setup();
    SPTest_CreateEntity("item_teamflag");
    int flag = SPTest_CreateEntity("item_teamflag");
    SetEntProp(flag, Prop_Send, "m_nFlagStatus", TF_FLAG_CARRIED);
    SetEntPropEnt(flag, Prop_Send, "m_hPrevOwner", g_iAlice);

    Event event = CreateEvent("teamplay_flag_event");
    event.SetInt("player", g_iAlice);
    event.SetInt("eventtype", 1);
    event.Fire();
    event = CreateEvent("teamplay_flag_event");
    event.SetInt("player", g_iAlice);
    event.SetInt("eventtype", TF_FLAG_CAPTURED);
    event.Fire();

    char expected[1024];
    FormatEx(expected, sizeof(expected), "{\"objective\": \"%d\", \"team\": \"2\", \"players\": [%s]}", EntIndexToEntRef(flag), ALICE);
    AssertEvent(-1, "objective_captured", expected);
    SPTest_AssertEquals(1, CountEvents("objective_captured"), "picking it up is no capture");
}

void FireRoundWin(int team, int reason)
{
    Event event = CreateEvent("teamplay_round_win");
    event.SetInt("team", team);
    event.SetInt("winreason", reason);
    event.Fire();
}

public void Test_ReportsRounds()
{
    Setup();
    Fire("teamplay_round_start");
    Fire("teamplay_round_active");
    Drain();
    AssertEvent(-1, "round_started", "{\"round\": 1}");

    g_iFakeScores[2] = 1;
    FireRoundWin(2, 1);
    Drain();
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"winner\": \"2\", \"reason\": \"all_points_captured\", \"scores\": {\"2\": 1, \"3\": 0}}");

    Fire("teamplay_round_start");
    Fire("teamplay_round_active");
    FireRoundWin(0, 5);
    Drain();
    AssertEvent(-1, "round_ended", "{\"round\": 2, \"reason\": \"stalemate\", \"scores\": {\"2\": 1, \"3\": 0}}");
}

public void Test_CountsNoRoundWhileWaitingForPlayers()
{
    Setup();
    g_hFakeGameRules.SetValue("m_bInWaitingForPlayers", 1);
    Fire("teamplay_round_active");

    SPTest_AssertEquals(0, CountEvents("round_started"));
}

public void Test_EndsARoundThatIsRestarted()
{
    Setup();
    Fire("teamplay_round_active");
    Fire("teamplay_round_start");
    Drain();
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"reason\": \"restarted\"}");
}

public void Test_ReportsTheModeOfAMission()
{
    Setup();
    PlayMvm(1, 7);
    SPTest_StartMap("mvm_decoy");
    Drain();

    AssertEvent(-1, "map_started", "{\"map\": \"mvm_decoy\", \"mode\": \"mvm\"}");
}

public void Test_ReportsWavesAsRounds()
{
    Setup();
    PlayMvm(1, 7);
    int robot = ConnectRobot("Scout");

    // Sent when the mission loads, before any wave.
    Fire("mvm_wave_failed");
    SPTest_AssertEquals(0, CountEvents("round_ended"));

    Fire("mvm_begin_wave");
    Fire("teamplay_round_active");
    Drain();
    AssertEvent(-1, "round_started", "{\"round\": 1, \"attributes\": {\"wave\": 1, \"waves\": 7}}");

    Event event = CreateEvent("teamplay_flag_event");
    event.SetInt("player", robot);
    event.SetInt("eventtype", TF_FLAG_CAPTURED);
    event.Fire();
    Drain();
    AssertEvent(-1, "tf:mvm_bomb_deployed", "{\"player\": {\"entity\": \"-2147483645\", \"class\": \"player\", \"name\": \"Scout\", \"team\": \"3\", \"bot\": true}}");

    FireRoundWin(3, 0);
    Fire("teamplay_round_start");
    Fire("mvm_wave_failed");
    Drain();
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"winner\": \"3\", \"reason\": \"bomb_deployed\", \"attributes\": {\"wave\": 1, \"waves\": 7}}");
    SPTest_AssertEquals(1, CountEvents("round_ended"));

    Fire("mvm_begin_wave");
    Fire("mvm_wave_complete");
    Drain();
    AssertEvent(-1, "round_ended", "{\"round\": 2, \"winner\": \"2\", \"reason\": \"wave_completed\", \"attributes\": {\"wave\": 1, \"waves\": 7}}");
}

public void Test_ReportsAMissionByItsName()
{
    Setup();
    Event event = CreateEvent("mvm_mission_complete");
    event.SetString("mission", "scripts/population/mvm_decoy_intermediate.pop");
    event.Fire();
    Drain();
    AssertEvent(-1, "tf:mvm_mission_completed", "{\"mission\": \"mvm_decoy_intermediate\"}");

    event = CreateEvent("mvm_mission_complete");
    event.SetString("mission", "mvm_decoy");
    event.Fire();
    AssertEvent(-1, "tf:mvm_mission_completed", "{\"mission\": \"mvm_decoy\"}");
}

public void Test_ReportsADestroyedTankOnce()
{
    Setup();
    int tank = SPTest_CreateEntity("tank_boss");
    SetEntProp(tank, Prop_Data, "m_iTeamNum", 3);

    int health[] = { 500, 40, 40 };
    for (int i = 0; i < sizeof(health); i++)
    {
        Event event = CreateEvent("npc_hurt");
        event.SetInt("entindex", tank);
        event.SetInt("health", health[i]);
        event.SetInt("damageamount", 90);
        event.SetInt("attacker_player", GetClientUserId(g_iAlice));
        event.Fire();
    }
    Drain();

    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"attacker\": %s, \"victim\": {\"entity\": \"%d\", \"class\": \"tank_boss\", \"team\": \"3\"}}", ALICE, EntIndexToEntRef(tank));
    AssertEvent(-1, "kill", expected);
    SPTest_AssertEquals(1, CountEvents("kill"));
}

public void Test_MarksGiantVictims()
{
    Setup();
    PlayMvm(1, 7);
    int robot = ConnectRobot("Giant Scout");
    SetEntProp(robot, Prop_Send, "m_bIsMiniBoss", 1);
    DeathEvent(robot, g_iAlice, "minigun").Fire();

    AssertBodyContains(-1, "\"bot\": true}, \"weapon\": \"minigun\", \"attributes\": {\"victim_giant\": true}}");
}

public void Test_ShowsBuildingsOnlyWhileTheyStand()
{
    StartWorld();
    int sentry = SPTest_CreateEntity("obj_sentrygun");
    SetEntProp(sentry, Prop_Send, "m_iHealth", 150);
    SetEntProp(sentry, Prop_Send, "m_iMaxHealth", 216);
    SetEntProp(sentry, Prop_Send, "m_iUpgradeLevel", 3);
    Tick();
    AssertBodyContains(-1, "\"kind\": \"building\", \"class\": \"obj_sentrygun\", \"position\": [0, 0, 0], \"yaw\": 0, \"health\": 150, \"max_health\": 216, \"attributes\": {\"level\": 3}}");
    Drain();

    SetEntProp(sentry, Prop_Send, "m_bCarried", 1);
    Tick();
    AssertBodyContains(-1, "\": null}}");
}

public void Test_ShowsControlPointsAndTheirCapture()
{
    StartWorld();
    int point    = SPTest_CreateEntity("team_control_point");
    int resource = SPTest_CreateEntity("tf_objective_resource");
    SetEntProp(point, Prop_Data, "m_iPointIndex", 2);
    SetEntPropString(point, Prop_Data, "m_iszPrintName", "the Middle");
    Tick();
    AssertBodyLacks(-1, "team_control_point");
    Drain();

    SetEntProp(resource, Prop_Send, "m_bCPIsVisible", 1, _, 2);
    SetEntProp(resource, Prop_Send, "m_iOwner", 2, _, 2);
    Tick();
    AssertBodyContains(-1, "\"kind\": \"objective\", \"class\": \"team_control_point\", \"name\": \"the Middle\", \"team\": \"2\", \"position\": [0, 0, 0], \"objective\": {\"type\": \"control_point\", \"progress\": 0.0, \"locked\": false}}");
    Drain();

    char expected[256];
    SetEntProp(resource, Prop_Send, "m_iCappingTeam", 3, _, 2);
    SetEntPropFloat(resource, Prop_Data, "m_flCapPercentages", 0.25, 2);
    Tick();
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": {\"objective\": {\"capturing\": \"3\", \"progress\": 0.75}}}}", EntIndexToEntRef(point));
    AssertWorld("PATCH", expected);
    Drain();

    SetEntProp(resource, Prop_Send, "m_iCappingTeam", 0, _, 2);
    SetEntProp(resource, Prop_Send, "m_iOwner", 3, _, 2);
    Tick();
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": {\"team\": \"3\", \"objective\": {\"capturing\": null, \"progress\": 0.0}}}}", EntIndexToEntRef(point));
    AssertWorld("PATCH", expected);
}

public void Test_ShowsTheFlagWithItsCarrier()
{
    StartWorld();
    int flag = SPTest_CreateEntity("item_teamflag");
    Tick();
    AssertBodyContains(-1, "\"objective\": {\"type\": \"flag\", \"state\": \"home\"}");
    Drain();

    SetEntProp(flag, Prop_Send, "m_nFlagStatus", TF_FLAG_CARRIED);
    SetEntPropEnt(flag, Prop_Send, "m_hPrevOwner", g_iBob);
    Tick();
    AssertBodyContains(-1, "\"objective\": {\"state\": \"carried\", \"carrier\": \"-2147483646\"}");
    Drain();

    SetEntProp(flag, Prop_Send, "m_nFlagStatus", TF_FLAG_DROPPED);
    Tick();
    AssertBodyContains(-1, "\"objective\": {\"state\": \"dropped\", \"carrier\": null}");
}

public void Test_ShowsThePayloadCart()
{
    StartWorld();
    SetEntPropString(SPTest_CreateEntity("func_tracktrain"), Prop_Data, "m_iName", "elevator");
    int cart = SPTest_CreateEntity("func_tracktrain");
    SetEntPropString(cart, Prop_Data, "m_iName", "cart");
    int watcher = SPTest_CreateEntity("team_train_watcher");
    SetEntPropString(watcher, Prop_Data, "m_iszTrain", "cart");
    SetEntProp(watcher, Prop_Data, "m_iTeamNum", 3);
    SetEntPropFloat(watcher, Prop_Send, "m_flTotalProgress", 0.5);
    Tick();

    char expected[256];
    FormatEx(expected, sizeof(expected), "\"%d\": {\"kind\": \"objective\", \"class\": \"func_tracktrain\", \"name\": \"Payload cart\", \"team\": \"3\", \"position\": [0, 0, 0], \"yaw\": 0, \"objective\": {\"type\": \"payload\", \"progress\": 0.5}}}}", EntIndexToEntRef(cart));
    AssertBodyContains(-1, expected);
    AssertBodyLacks(-1, "team_train_watcher");
}

public void Test_ShowsTheClockWithoutResendingIt()
{
    StartWorld();
    int timer    = SPTest_CreateEntity("team_round_timer");
    int resource = SPTest_CreateEntity("tf_objective_resource");
    SPTest_SetEntityNetClass(timer, "CTeamRoundTimer");
    SetEntProp(resource, Prop_Send, "m_iTimerToShowInHUD", timer);
    SetEntPropFloat(timer, Prop_Send, "m_flTimerEndTime", GetGameTime() + 300.0);
    Tick();
    AssertBodyContains(-1, "\"state\": \"running\", \"ends_at\": \"2025-01-01T00:05:0");
    Drain();

    for (int i = 0; i < 20; i++)
    {
        SPTest_AssertEquals(0, Tick(), "the clock only ran on");
    }

    SetEntProp(timer, Prop_Send, "m_bTimerPaused", 1);
    Tick();
    AssertWorld("PATCH", "{\"round\": {\"ends_at\": null}}");
}

public void Test_ShowsRobotsOnlyWhileAlive()
{
    StartWorld();
    PlayMvm(2, 7);
    g_hFakeGameRules.SetValue("m_iRoundState", TF_STATE_BETWEEN_ROUNDS);
    int robot = ConnectRobot("Giant Scout");
    Tick();
    AssertBodyLacks(-1, "Giant Scout");
    AssertBodyContains(-1, "{\"map\": \"itemtest\", \"mode\": \"mvm\", \"teams\": {\"2\": {\"name\": \"RED\", \"color\": \"#b8383b\"}, \"3\": {\"name\": \"BLU\", \"color\": \"#5885a2\"}}, \"round\": {\"number\": 1, \"state\": \"setup\", \"attributes\": {\"wave\": 2, \"waves\": 7}}");
    Drain();

    SetEntProp(robot, Prop_Send, "m_bIsMiniBoss", 1);
    SetAlive(robot, 1600);
    Tick();
    AssertWorld("PATCH", "{\"entities\": {\"-2147483645\": {\"kind\": \"player\", \"class\": \"player\", \"bot\": true, \"team\": \"3\", \"position\": [0, 0, 0], \"yaw\": 0, \"alive\": true, \"health\": 1600, \"player\": {\"name\": \"Giant Scout\"}, \"attributes\": {\"class\": \"scout\", \"giant\": true}}}}");
    Drain();

    SetAlive(robot, 0);
    Tick();
    AssertWorld("PATCH", "{\"entities\": {\"-2147483645\": null}}");
}

public void Test_ReportsMiniCrits()
{
    Setup();
    Event event = DeathEvent(g_iBob, g_iAlice, "");
    event.SetInt("crit_type", 1);
    event.SetInt("customkill", sizeof(g_sTfCustomKills));
    event.Fire();

    AssertEvent(-1, "kill", "{\"attacker\": " ... ALICE... ", \"victim\": " ... BOB... ", \"attributes\": {\"crit\": \"mini\"}}");
}

public void Test_IgnoresEventsOfPlayersWhoAreGone()
{
    Setup();
    int   sent  = RIPExtFake_RequestCount();

    Event event = CreateEvent("player_death");
    event.SetInt("userid", 99);
    event.Fire();

    event = CreateEvent("player_chargedeployed");
    event.SetInt("userid", 99);
    event.Fire();

    event = CreateEvent("player_builtobject");
    event.SetInt("userid", 99);
    event.SetInt("object", 2);
    event.SetInt("index", SPTest_CreateEntity("obj_sentrygun"));
    event.Fire();

    event = CreateEvent("teamplay_flag_event");
    event.SetInt("player", 20);
    event.SetInt("eventtype", TF_FLAG_CAPTURED);
    event.Fire();

    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());
}

public void Test_ReportsTheDestructionOfABuildingOfTheMap()
{
    Setup();
    int   sentry = SPTest_CreateEntity("obj_sentrygun");
    Event event  = CreateEvent("object_destroyed");
    event.SetInt("attacker", GetClientUserId(g_iAlice));
    event.SetInt("objecttype", 2);
    event.SetInt("index", sentry);
    event.Fire();

    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"attacker\": %s, \"building\": {\"entity\": \"%d\", \"class\": \"obj_sentrygun\"}}", ALICE, EntIndexToEntRef(sentry));
    AssertEvent(-1, "tf:building_destroyed", expected);
}

public void Test_IgnoresTheDestructionOfSappers()
{
    Setup();
    Event event = CreateEvent("object_destroyed");
    event.SetInt("userid", GetClientUserId(g_iBob));
    event.SetInt("objecttype", 3);
    event.SetInt("index", SPTest_CreateEntity("obj_attachment_sapper"));
    event.Fire();

    SPTest_AssertEquals(0, CountEvents("tf:building_destroyed"));
}

public void Test_IgnoresCapturesOfObjectivesItCannotFind()
{
    Setup();
    SetEntProp(SPTest_CreateEntity("team_control_point"), Prop_Data, "m_iPointIndex", 0);
    Event event = CreateEvent("teamplay_point_captured");
    event.SetInt("cp", 1);
    event.SetInt("team", 2);
    event.Fire();

    // At home, so nobody can have captured it.
    SPTest_CreateEntity("item_teamflag");
    event = CreateEvent("teamplay_flag_event");
    event.SetInt("player", g_iAlice);
    event.SetInt("eventtype", TF_FLAG_CAPTURED);
    event.Fire();
    Drain();

    SPTest_AssertEquals(0, CountEvents("objective_captured"));
}

public void Test_CountsAnArenaRoundOnce()
{
    Setup();
    Fire("teamplay_round_active");
    Fire("arena_round_start");
    Drain();

    SPTest_AssertEquals(1, CountEvents("round_started"));
    SPTest_AssertEquals(0, CountEvents("round_ended"));
}

public void Test_ReportsAWaveLostWithoutTheBomb()
{
    Setup();
    PlayMvm(3, 0);
    Fire("mvm_begin_wave");

    // The players' win is reported by mvm_wave_complete.
    FireRoundWin(2, 0);
    Drain();
    SPTest_AssertEquals(0, CountEvents("round_ended"));

    FireRoundWin(3, 0);
    Drain();
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"winner\": \"3\", \"reason\": \"wave_failed\", \"attributes\": {\"wave\": 3}}");
}

public void Test_ReportsAWaveWithoutItsNumber()
{
    Setup();
    g_hFakeGameRules.SetValue("m_bPlayingMannVsMachine", 1);
    Fire("mvm_begin_wave");
    Drain();

    AssertEvent(-1, "round_started", "{\"round\": 1}");
}

public void Test_IgnoresDamageThatDestroysNoTank()
{
    Setup();
    Event event = CreateEvent("npc_hurt");
    event.SetInt("entindex", SPTest_CreateEntity("headless_hatman"));
    event.SetInt("health", 10);
    event.SetInt("damageamount", 90);
    event.SetInt("attacker_player", GetClientUserId(g_iAlice));
    event.Fire();

    SPTest_AssertEquals(0, CountEvents("kill"));
}

void AssertRoundState(const char[] expected, int number)
{
    char state[16];
    g_hFakeGameRules.SetValue("m_iRoundState", number);
    Nodex_TfRoundState(state, sizeof(state));
    SPTest_AssertStrEquals(expected, state, "round state %d", number);
}

public void Test_NamesTheStatesOfARound()
{
    Setup();
    AssertRoundState("waiting", TF_STATE_STARTGAME);
    AssertRoundState("setup", TF_STATE_PREROUND);
    AssertRoundState("running", TF_STATE_RUNNING);
    AssertRoundState("ended", 5);
    AssertRoundState("running", TF_STATE_SUDDEN_DEATH);
    AssertRoundState("setup", TF_STATE_BETWEEN_ROUNDS);

    g_hFakeGameRules.SetValue("m_bInOvertime", 1);
    AssertRoundState("overtime", TF_STATE_RUNNING);
    g_hFakeGameRules.SetValue("m_bInSetup", 1);
    AssertRoundState("setup", TF_STATE_RUNNING);
    g_hFakeGameRules.SetValue("m_bInWaitingForPlayers", 1);
    AssertRoundState("waiting", TF_STATE_RUNNING);
}

int CreateTimerEntity(float remaining, bool paused)
{
    int timer = SPTest_CreateEntity("team_round_timer");
    SPTest_SetEntityNetClass(timer, "CTeamRoundTimer");
    SetEntPropFloat(timer, Prop_Send, "m_flTimerEndTime", GetGameTime() + remaining);
    SetEntProp(timer, Prop_Send, "m_bTimerPaused", paused);
    return timer;
}

public void Test_ShowsTheKothClockThatRuns()
{
    Setup();
    int red  = CreateTimerEntity(60.0, false);
    int blue = CreateTimerEntity(120.0, true);
    g_hFakeGameRules.SetValue("m_bPlayingKoth", 1);
    g_hFakeGameRules.SetValue("m_hRedKothTimer", red);
    g_hFakeGameRules.SetValue("m_hBlueKothTimer", blue);
    SPTest_AssertEquals(GetTime() + 60, Nodex_TfEndsAt());

    SetEntProp(red, Prop_Send, "m_bTimerPaused", 1);
    SPTest_AssertEquals(NODEX_UNSET, Nodex_TfEndsAt(), "nobody holds the point");

    SetEntProp(blue, Prop_Send, "m_bTimerPaused", 0);
    SPTest_AssertEquals(GetTime() + 120, Nodex_TfEndsAt());
}

public void Test_ShowsNoClockThatRanOut()
{
    Setup();
    int resource = SPTest_CreateEntity("tf_objective_resource");
    SetEntProp(resource, Prop_Send, "m_iTimerToShowInHUD", CreateTimerEntity(0.0, false));

    SPTest_AssertEquals(NODEX_UNSET, Nodex_TfEndsAt());
}

public void Test_ShowsTheTankAndTheBomb()
{
    StartWorld();
    PlayMvm(1, 7);
    int tank = SPTest_CreateEntity("tank_boss");
    SetEntProp(tank, Prop_Data, "m_iTeamNum", 3);
    SetEntProp(tank, Prop_Data, "m_iHealth", 20000);
    SetEntProp(tank, Prop_Data, "m_iMaxHealth", 25000);
    SPTest_CreateEntity("item_teamflag");
    Tick();
    AssertBodyContains(-1, "\"kind\": \"npc\", \"class\": \"tank_boss\", \"team\": \"3\", \"position\": [0, 0, 0], \"yaw\": 0, \"alive\": true, \"health\": 20000, \"max_health\": 25000}");
    AssertBodyContains(-1, "\"class\": \"item_teamflag\", \"name\": \"Bomb\", \"position\": [0, 0, 0], \"objective\": {\"type\": \"bomb\", \"state\": \"home\"}");
    Drain();

    SetEntProp(tank, Prop_Data, "m_iHealth", -50);
    Tick();
    char expected[128];
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": {\"alive\": false, \"health\": 0}}}", EntIndexToEntRef(tank));
    AssertWorld("PATCH", expected);
}

public void Test_ShowsOnlyThePointsOfTheStageBeingPlayed()
{
    StartWorld();
    int point    = SPTest_CreateEntity("team_control_point");
    int resource = SPTest_CreateEntity("tf_objective_resource");
    SetEntProp(point, Prop_Data, "m_iPointIndex", 1);
    SetEntProp(resource, Prop_Send, "m_bCPIsVisible", 1, _, 1);
    SetEntProp(resource, Prop_Send, "m_bPlayingMiniRounds", 1);
    Tick();
    AssertBodyLacks(-1, "team_control_point");
    Drain();

    SetEntProp(resource, Prop_Send, "m_bInMiniRound", 1, _, 1);
    SetEntProp(resource, Prop_Send, "m_bCPLocked", 1, _, 1);
    Tick();
    AssertBodyContains(-1, "\"objective\": {\"type\": \"control_point\", \"progress\": 0.0, \"locked\": true}");
}

public void Test_HidesDisabledObjectives()
{
    StartWorld();
    int flag = SPTest_CreateEntity("item_teamflag");
    SetEntProp(flag, Prop_Send, "m_bDisabled", 1);

    SetEntPropString(SPTest_CreateEntity("func_tracktrain"), Prop_Data, "m_iName", "cart");
    int disabled = SPTest_CreateEntity("team_train_watcher");
    SetEntPropString(disabled, Prop_Data, "m_iszTrain", "cart");
    SetEntProp(disabled, Prop_Data, "m_bDisabled", 1);

    // One without a train, and one whose train is not there.
    SPTest_CreateEntity("team_train_watcher");
    SetEntPropString(SPTest_CreateEntity("team_train_watcher"), Prop_Data, "m_iszTrain", "gone");
    Tick();

    AssertBodyLacks(-1, "\"kind\": \"objective\"");
}

public void Test_ShowsACartOfSeveralStagesOnce()
{
    StartWorld();
    SetEntPropString(SPTest_CreateEntity("func_tracktrain"), Prop_Data, "m_iName", "cart");
    for (int i = 0; i < 2; i++)
    {
        SetEntPropString(SPTest_CreateEntity("team_train_watcher"), Prop_Data, "m_iszTrain", "cart");
    }

    Nodex_ReadWorld();

    // Alice, Bob and the cart.
    SPTest_AssertEquals(3, g_Sent.entities.Length);
}

public void Test_HidesTheBlueprintOfABuilding()
{
    StartWorld();
    SetEntProp(SPTest_CreateEntity("obj_dispenser"), Prop_Send, "m_bPlacing", 1);
    Tick();

    AssertBodyLacks(-1, "obj_dispenser");
}
