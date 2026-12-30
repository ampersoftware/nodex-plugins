// Copyright (c) 2026 Amper Software S.R.L.

// Counter-Strike: Source and Global Offensive: their events, and what they put in the world.

#include "../nodex.sp"
#include "testing.sp"

void SetupCs()
{
    Setup("cstrike", "csgo");
    int resource = SPTest_CreateEntity("cs_player_manager");
    SetEntPropVector(resource, Prop_Send, "m_bombsiteCenterA", { 1000.0, 0.0, 0.0 });
    SetEntPropVector(resource, Prop_Send, "m_bombsiteCenterB", { -1000.0, 0.0, 0.0 });
    g_iFakePlayerResource = resource;
}

void SkipUnlessGo()
{
    if (!g_bCsGo)
    {
        SPTest_Skip("only Global Offensive has this");
    }
}

void FireRoundEnd(int winner, const char[] message)
{
    Event event = CreateEvent("round_end");
    event.SetInt("winner", winner);
    event.SetString("message", message);
    event.Fire();
}

void FireBomb(const char[] name, int client)
{
    Event event = CreateEvent(name);
    event.SetInt("userid", GetClientUserId(client));
    event.SetInt("site", 97);
    event.Fire();
}

void AssertGameEvent(const char[] name, const char[] expected)
{
    char type[64];
    Nodex_GameType(name, type, sizeof(type));
    AssertEvent(-1, type, expected);
}

int PlantBomb(float x)
{
    int   bomb = SPTest_CreateEntity("planted_c4");
    float position[3];
    position[0] = x;
    SetEntPropVector(bomb, Prop_Data, "m_vecAbsOrigin", position);
    SetEntProp(bomb, Prop_Send, "m_bBombTicking", 1);
    SetEntPropFloat(bomb, Prop_Send, "m_flC4Blow", GetGameTime() + 40.0);
    return bomb;
}

public void Test_ReportsSpawnsOfPlayersWithATeam()
{
    SetupCs();
    FireSpawn(g_iAlice);
    AssertEvent(-1, "player_spawned", "{\"player\": " ... ALICE... "}");
    Drain();

    int sent = RIPExtFake_RequestCount();
    ChangeClientTeam(g_iAlice, 0);
    FireSpawn(g_iAlice);
    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());
}

public void Test_ReportsAKill()
{
    SetupCs();
    Event event = DeathEvent(g_iBob, g_iAlice, "awp");
    event.SetBool("headshot", true);
    event.Fire();
    AssertEvent(-1, "kill", "{\"attacker\": " ... ALICE... ", \"victim\": " ... BOB... ", \"weapon\": \"awp\", \"attributes\": {\"headshot\": true}}");
}

public void Test_ReportsADeathNobodyCaused()
{
    SetupCs();
    DeathEvent(g_iAlice, 0, "world").Fire();
    AssertEvent(-1, "kill", "{\"victim\": " ... ALICE... ", \"weapon\": \"world\"}");
}

public void Test_ReportsAssistsAndPenetration()
{
    SetupCs();
    SkipUnlessGo();
    Event event = DeathEvent(g_iBob, 0, "ak47");
    event.SetInt("assister", GetClientUserId(g_iAlice));
    event.SetInt("penetrated", 1);
    event.Fire();
    AssertEvent(-1, "kill", "{\"victim\": " ... BOB... ", \"assisters\": [" ... ALICE... "], \"weapon\": \"ak47\", \"attributes\": {\"penetrated\": 1}}");
}

public void Test_ReportsARoundWithTheScoreAfterIt()
{
    SetupCs();
    Fire("round_start");
    AssertEvent(-1, "round_started", "{\"round\": 1}");
    Drain();

    FireRoundEnd(2, g_bCsGo ? "#SFUI_Notice_Target_Bombed" : "#Target_Bombed");
    // The game may count it only after the event.
    g_iFakeScores[2] = 1;
    SPTest_Wait(2);
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"winner\": \"2\", \"reason\": \"target_bombed\", \"scores\": {\"2\": 1, \"3\": 0}}");
}

public void Test_LeavesOutTheWinnerOfADraw()
{
    SetupCs();
    Fire("round_start");
    Drain();
    FireRoundEnd(1, "#Round_Draw");
    SPTest_Wait(2);
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"reason\": \"round_draw\", \"scores\": {\"2\": 0, \"3\": 0}}");
}

public void Test_CountsNoRoundsInAWarmup()
{
    SetupCs();
    SkipUnlessGo();
    g_hFakeGameRules.SetValue("m_bWarmupPeriod", 1);
    Fire("round_start");
    SPTest_AssertEquals(0, Nodex_CurrentRound());

    g_hFakeGameRules.SetValue("m_bWarmupPeriod", 0);
    Fire("round_start");
    SPTest_AssertEquals(1, Nodex_CurrentRound());

    g_hFakeGameRules.SetValue("m_bWarmupPeriod", 1);
    Fire("round_start");
    Drain();
    SPTest_AssertEquals(0, Nodex_CurrentRound(), "a warmup ends the round");
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"reason\": \"restarted\"}");
}

public void Test_ReportsTheBombWithItsSite()
{
    SetupCs();
    SetEntPropVector(g_iAlice, Prop_Data, "m_vecAbsOrigin", { -900.0, 50.0, 0.0 });
    SetEntPropVector(g_iAlice, Prop_Send, "m_vecOrigin", { -900.0, 50.0, 0.0 });
    FireBomb("bomb_planted", g_iAlice);
    AssertGameEvent("bomb_planted", "{\"player\": " ... ALICE... ", \"site\": \"B\"}");
    Drain();

    SetEntProp(g_iBob, Prop_Send, "m_bHasDefuser", 1);
    FireBomb("bomb_defused", g_iBob);
    AssertGameEvent("bomb_defused", "{\"player\": " ... BOB... ", \"attributes\": {\"kit\": true}, \"site\": \"B\"}");
    Drain();

    FireBomb("bomb_exploded", g_iAlice);
    AssertGameEvent("bomb_exploded", "{\"site\": \"B\"}");
}

public void Test_FindsTheSiteOfABombPlantedBeforeTheReload()
{
    SetupCs();
    PlantBomb(950.0);
    FireBomb("bomb_exploded", g_iAlice);
    AssertGameEvent("bomb_exploded", "{\"site\": \"A\"}");
}

public void Test_LeavesTheSiteOutWhenTheMapHasNone()
{
    SetupCs();
    g_iFakePlayerResource = SPTest_CreateEntity("cs_player_manager");
    FireBomb("bomb_exploded", g_iAlice);
    AssertGameEvent("bomb_exploded", "{}");
}

public void Test_ReportsAnInventoryWithEveryGrenade()
{
    SetupCs();
    SetAlive(g_iAlice, 100);
    SetAlive(g_iBob, 0);
    GiveSlotWeapon(g_iAlice, "weapon_ak47", 0, 30, 2);
    GiveSlotWeapon(g_iAlice, "weapon_knife", 2);
    GiveSlotWeapon(g_iAlice, "weapon_flashbang", 3, -1, 12);
    GiveSlotWeapon(g_iAlice, "weapon_hegrenade", 3, -1, 11);
    GiveSlotWeapon(g_iAlice, "weapon_c4", 4);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 90, _, 2);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 2, _, 12);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 1, _, 11);

    SPTest_Advance(1.1);
    AssertBodyContains(-1, "\"items\": [{\"slot\": \"primary\", \"class\": \"ak47\", \"attributes\": {\"clip\": 30, \"ammo\": 90}}, {\"slot\": \"melee\", \"class\": \"knife\"}, {\"slot\": \"grenade\", \"class\": \"flashbang\", \"count\": 2}, {\"slot\": \"grenade\", \"class\": \"hegrenade\", \"count\": 1}, {\"slot\": \"equipment\", \"class\": \"c4\"}]");
}

public void Test_DoesNotReportAnInventoryForItsAmmunition()
{
    SetupCs();
    SetAlive(g_iAlice, 100);
    SetAlive(g_iBob, 0);
    int rifle = GiveSlotWeapon(g_iAlice, "weapon_ak47", 0, 30, 2);
    GiveSlotWeapon(g_iAlice, "weapon_flashbang", 3, -1, 12);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 2, _, 12);
    SPTest_Advance(1.1);
    Drain();

    SetEntProp(rifle, Prop_Send, "m_iClip1", 12);
    SPTest_Advance(15.0);
    Drain();
    SPTest_AssertEquals(1, CountEvents("player_inventory"), "it only shot");

    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 1, _, 12);
    SPTest_Advance(1.1);
    Drain();
    SPTest_AssertEquals(2, CountEvents("player_inventory"), "it threw one");
    AssertBodyContains(-1, "\"clip\": 12");
}

public void Test_NamesVariantsAsTheKillEventDoes()
{
    SetupCs();
    SkipUnlessGo();
    int weapon = SPTest_CreateEntity("weapon_m4a1");
    SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", 60);
    char name[64];
    Nodex_WeaponName(weapon, name, sizeof(name));
    SPTest_AssertStrEquals("m4a1_silencer", name);
}

public void Test_NamesTheMode()
{
    SetupCs();
    SkipUnlessGo();
    SPTest_GameConVar("game_type", "0");
    SPTest_GameConVar("game_mode", "1");
    char mode[32];
    Nodex_GetMode(mode, sizeof(mode));
    SPTest_AssertStrEquals("competitive", mode);
}

public void Test_ShowsTheWorld()
{
    SetupCs();
    g_bWorldSending = false;
    SetAlive(g_iAlice, 62);
    SetAlive(g_iBob, 0);
    SetEntProp(g_iAlice, Prop_Data, "m_iMaxHealth", 100);
    SetEntProp(g_iBob, Prop_Data, "m_iMaxHealth", 100);
    SetEntPropEnt(g_iAlice, Prop_Send, "m_hActiveWeapon", GiveSlotWeapon(g_iAlice, "weapon_ak47", 0));
    SetEntPropEnt(g_iBob, Prop_Send, "m_hActiveWeapon", -1);
    g_iFakeScores[3] = 5;

    Tick();
    AssertBodyContains(-1, "\"teams\": {\"2\": {\"name\": \"Terrorists\", \"color\": \"#d6a54a\", \"score\": 0}, \"3\": {\"name\": \"Counter-Terrorists\", \"color\": \"#5b8fd6\", \"score\": 5}}");
    AssertBodyContains(-1, "\"health\": 62, \"max_health\": 100, \"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"attributes\": {\"weapon\": \"ak47\"}}");
}

public void Test_ShowsTheStatesOfARound()
{
    SetupCs();
    g_bWorldSending = false;
    g_hFakeGameRules.SetValue("m_bFreezePeriod", 1);
    g_hFakeGameRules.SetValue("m_iRoundTime", 120);
    g_hFakeGameRules.SetValue("m_fRoundStartTime", GetGameTime() + 10.0);
    Fire("round_start");
    Drain();
    Tick();
    AssertBodyContains(-1, "\"round\": {\"number\": 1, \"state\": \"setup\", \"ends_at\": \"2025-01-01T00:00:10Z\"}");
    Drain();

    g_hFakeGameRules.SetValue("m_bFreezePeriod", 0);
    Tick();
    AssertWorld("PATCH", "{\"round\": {\"state\": \"running\", \"ends_at\": \"2025-01-01T00:02:10Z\"}}");
    Drain();

    int  bomb = PlantBomb(-1000.0);
    char expected[512];
    Tick();
    FormatEx(expected, sizeof(expected), "\"%d\": {\"kind\": \"objective\", \"class\": \"planted_c4\", \"team\": \"2\", \"position\": [-1000, 0, 0], \"objective\": {\"type\": \"bomb\", \"site\": \"B\"}}", EntIndexToEntRef(bomb));
    AssertBodyContains(-1, expected);
    AssertBodyContains(-1, "\"state\": \"bomb_planted\"");
    Drain();

    SetEntProp(bomb, Prop_Send, "m_bBombTicking", 0);
    FireRoundEnd(3, "#Bomb_Defused");
    SPTest_Wait(2);
    Drain();
    SPTest_Advance(0.5);
    AssertBodyContains(-1, "\"state\": \"ended\", \"ends_at\": null");
    FormatEx(expected, sizeof(expected), "\"%d\": null", EntIndexToEntRef(bomb));
    AssertBodyContains(-1, expected);
}

public void Test_ShowsGrenadesAndHostages()
{
    SetupCs();
    g_bWorldSending = false;
    Tick();
    Drain();

    int grenade = SPTest_CreateEntity("flashbang_projectile");
    SetEntProp(grenade, Prop_Data, "m_iTeamNum", 2);
    int hostage = SPTest_CreateEntity("hostage_entity");
    SetEntProp(hostage, Prop_Data, "m_iHealth", 80);
    SetEntProp(hostage, Prop_Data, "m_iMaxHealth", 100);
    Tick();

    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": {\"kind\": \"projectile\", \"class\": \"flashbang_projectile\", \"team\": \"2\", \"position\": [0, 0, 0]}, \"%d\": {\"kind\": \"npc\", \"class\": \"hostage_entity\", \"position\": [0, 0, 0], \"yaw\": 0, \"alive\": true, \"health\": 80, \"max_health\": 100}}}", EntIndexToEntRef(grenade), EntIndexToEntRef(hostage));
    AssertWorld("PATCH", expected);
}
