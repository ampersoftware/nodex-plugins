// Copyright (c) 2026 Amper Software S.R.L.

// Day of Defeat: Source: its events, and what it puts in the world.

#include "../nodex.sp"
#include "testing.sp"

int g_iResource;
int g_iChurch;
int g_iBridge;

int CreateFlag(const char[] name, const float position[3], int index)
{
    int flag = SPTest_CreateEntity("dod_control_point");
    SetEntPropString(flag, Prop_Data, "m_iszPrintName", name);
    SetEntPropVector(flag, Prop_Data, "m_vecAbsOrigin", position);
    SetEntPropVector(g_iResource, Prop_Send, "m_vCPPositions", position, index);
    SetEntProp(g_iResource, Prop_Send, "m_bCPIsVisible", 1, _, index);
    return flag;
}

void SetupDod()
{
    Setup("dod");
    SetEntProp(g_iAlice, Prop_Send, "m_iPlayerClass", 0);
    SetEntProp(g_iBob, Prop_Send, "m_iPlayerClass", 4);
    for (int team = 2; team <= 3; team++)
    {
        g_iFakeTeams[team] = SPTest_CreateEntity("dod_team_manager");
    }

    g_iResource = SPTest_CreateEntity("dod_objective_resource");
    SetEntProp(g_iResource, Prop_Send, "m_iNumControlPoints", 2);
    // The other way around than the entities were created.
    g_iChurch = CreateFlag("Church", { -512.0, 940.0, 32.0 }, 1);
    g_iBridge = CreateFlag("Bridge", { 1010.0, 300.0, 0.0 }, 0);
}

void FireWin(int team)
{
    Event event = CreateEvent("dod_round_win");
    event.SetInt("team", team);
    event.Fire();
}

public void Test_ReportsASpawnWithItsClass()
{
    SetupDod();
    FireSpawn(g_iBob);
    AssertEvent(-1, "player_spawned", "{\"player\": " ... BOB... ", \"attributes\": {\"class\": \"machinegunner\"}}");
    Drain();

    int sent = RIPExtFake_RequestCount();
    SetEntProp(g_iBob, Prop_Send, "m_iPlayerClass", -1);
    FireSpawn(g_iBob);
    SPTest_AssertEquals(sent, RIPExtFake_RequestCount(), "without a class");
}

public void Test_ReportsAKill()
{
    SetupDod();
    DeathEvent(g_iBob, g_iAlice, "garand").Fire();
    AssertEvent(-1, "kill", "{\"attacker\": " ... ALICE... ", \"victim\": " ... BOB... ", \"weapon\": \"garand\"}");
}

public void Test_ReportsACapturedFlag()
{
    SetupDod();
    char cappers[2];
    cappers[0]  = g_iAlice;
    Event event = CreateEvent("dod_point_captured");
    event.SetInt("cp", 1);
    event.SetString("cpname", "Church");
    event.SetString("cappers", cappers);
    event.Fire();

    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"objective\": \"%d\", \"name\": \"Church\", \"team\": \"2\", \"players\": [%s]}", EntIndexToEntRef(g_iChurch), ALICE);
    AssertEvent(-1, "objective_captured", expected);
}

public void Test_ReportsARoundWithTheRoundsWon()
{
    SetupDod();
    Fire("dod_round_start");
    SPTest_AssertEquals(0, Nodex_CurrentRound(), "nobody can move yet");
    Fire("dod_round_active");
    AssertEvent(-1, "round_started", "{\"round\": 1}");
    Drain();

    FireWin(2);
    Event event = CreateEvent("dod_win_panel");
    event.SetInt("final_event", 2);
    event.Fire();
    SetEntProp(g_iFakeTeams[2], Prop_Send, "m_iRoundsWon", 1);
    SPTest_Wait(2);
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"winner\": \"2\", \"reason\": \"all_flags_captured\", \"scores\": {\"2\": 1, \"3\": 0}}");
}

public void Test_EndsARoundThatIsRestarted()
{
    SetupDod();
    Fire("dod_round_active");
    Drain();
    Fire("dod_round_start");
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"reason\": \"restarted\"}");
}

public void Test_CountsNoRoundsInAWarmup()
{
    SetupDod();
    Fire("dod_warmup_begins");
    Fire("dod_round_active");
    SPTest_AssertEquals(0, Nodex_CurrentRound());

    Fire("dod_warmup_ends");
    Fire("dod_round_active");
    SPTest_AssertEquals(1, Nodex_CurrentRound());

    Fire("dod_warmup_begins");
    SPTest_StartMap("dod_flash");
    Fire("dod_round_active");
    SPTest_AssertEquals(1, Nodex_CurrentRound(), "a warmup ends with the map");
}

public void Test_ReportsAnInventory()
{
    SetupDod();
    SetAlive(g_iAlice, 100);
    SetAlive(g_iBob, 0);
    GiveSlotWeapon(g_iAlice, "weapon_garand", 0, 8, 1);
    GiveSlotWeapon(g_iAlice, "weapon_amerknife", 2);
    GiveSlotWeapon(g_iAlice, "weapon_frag_us", 3, -1, 5);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 80, _, 1);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 2, _, 5);

    SPTest_Advance(1.1);
    AssertBodyContains(-1, "\"items\": [{\"slot\": \"primary\", \"class\": \"garand\", \"attributes\": {\"clip\": 8, \"ammo\": 80}}, {\"slot\": \"melee\", \"class\": \"amerknife\"}, {\"slot\": \"grenade\", \"class\": \"frag_us\", \"count\": 2}]");
}

public void Test_ShowsTheWorld()
{
    SetupDod();
    g_bWorldSending = false;
    g_hFakeGameRules.SetValue("m_iRoundState", DOD_STATE_RUNNING);
    SetEntProp(g_iResource, Prop_Send, "m_iOwner", 3, _, 1);
    SetEntProp(g_iResource, Prop_Send, "m_iCappingTeam", 2, _, 1);
    SetEntProp(g_iFakeTeams[3], Prop_Send, "m_iRoundsWon", 2);

    Tick();
    AssertBodyContains(-1, "\"teams\": {\"2\": {\"name\": \"Allies\", \"color\": \"#4c7a4c\", \"score\": 0}, \"3\": {\"name\": \"Axis\", \"color\": \"#a83c3c\", \"score\": 2}}, \"round\": {\"number\": 1, \"state\": \"running\"}");
    AssertBodyContains(-1, "\"attributes\": {\"class\": \"rifleman\"}");

    char expected[512];
    FormatEx(expected, sizeof(expected), "\"%d\": {\"kind\": \"objective\", \"class\": \"dod_control_point\", \"name\": \"Church\", \"team\": \"3\", \"position\": [-512, 940, 32], \"objective\": {\"type\": \"control_point\", \"capturing\": \"2\"}}", EntIndexToEntRef(g_iChurch));
    AssertBodyContains(-1, expected);
    FormatEx(expected, sizeof(expected), "\"%d\": {\"kind\": \"objective\", \"class\": \"dod_control_point\", \"name\": \"Bridge\", \"position\": [1010, 300, 0], \"objective\": {\"type\": \"control_point\"}}", EntIndexToEntRef(g_iBridge));
    AssertBodyContains(-1, expected);
    Drain();

    SetEntProp(g_iResource, Prop_Send, "m_iOwner", 2, _, 1);
    SetEntProp(g_iResource, Prop_Send, "m_iCappingTeam", 0, _, 1);
    SetEntProp(g_iResource, Prop_Send, "m_bCPIsVisible", 0, _, 0);
    g_hFakeGameRules.SetValue("m_iRoundState", 5);
    Tick();
    FormatEx(expected, sizeof(expected), "{\"round\": {\"state\": \"ended\"}, \"entities\": {\"%d\": {\"team\": \"2\", \"objective\": {\"capturing\": null}}, \"%d\": null}}", EntIndexToEntRef(g_iChurch), EntIndexToEntRef(g_iBridge));
    AssertWorld("PATCH", expected);
}

public void Test_ShowsWaitingAndSetup()
{
    SetupDod();
    g_bWorldSending = false;
    Tick();
    AssertBodyContains(-1, "\"state\": \"waiting\"");
    Drain();
    g_hFakeGameRules.SetValue("m_iRoundState", DOD_STATE_PREROUND);
    Tick();
    AssertBodyContains(-1, "\"state\": \"setup\"");
}

public void Test_ShowsWhatIsFired()
{
    SetupDod();
    g_bWorldSending = false;
    Tick();
    Drain();
    SPTest_CreateEntity("rocket_bazooka");
    Tick();
    AssertBodyContains(-1, "\"kind\": \"projectile\", \"class\": \"rocket_bazooka\"");
}
