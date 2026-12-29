// Copyright (c) 2026 Amper Software S.R.L.

// Left 4 Dead and Left 4 Dead 2: their events, and what they put in the world.

#include "../nodex.sp"
#include "testing.sp"

// Alice is Zoey, and Bob is a Hunter.
void SetupL4d()
{
    Setup("left4dead", "left4dead2");
    strcopy(g_sFakeModels[g_iAlice], sizeof(g_sFakeModels[]), "models/survivors/survivor_teenangst.mdl");
    SetEntProp(g_iBob, Prop_Send, "m_zombieClass", 3);
}

void SkipUnlessL4d2()
{
    if (!g_bL4d2)
    {
        SPTest_Skip("only Left 4 Dead 2 has this");
    }
}

void AssertGameEvent(const char[] name, const char[] expected)
{
    char type[64];
    Nodex_GameType(name, type, sizeof(type));
    AssertEvent(-1, type, expected);
}

Event IncapacitatedEvent(int client)
{
    Event event = CreateEvent("player_incapacitated");
    event.SetInt("userid", GetClientUserId(client));
    return event;
}

void FireHelped(const char[] name, int helper, int subject)
{
    Event event = CreateEvent(name);
    event.SetInt("userid", GetClientUserId(helper));
    event.SetInt("subject", GetClientUserId(subject));
    event.Fire();
}

void StartL4dRound()
{
    Fire("round_start");
    SPTest_Wait(2);
    Drain();
}

public void Test_ReportsSpawnsAsWhoTheyAre()
{
    SetupL4d();
    FireSpawn(g_iAlice);
    AssertEvent(-1, "player_spawned", "{\"player\": " ... ALICE... ", \"attributes\": {\"survivor\": \"zoey\"}}");
    Drain();
    FireSpawn(g_iBob);
    AssertEvent(-1, "player_spawned", "{\"player\": " ... BOB... ", \"attributes\": {\"infected\": \"hunter\"}}");
    Drain();

    int sent = RIPExtFake_RequestCount();
    SetEntProp(g_iBob, Prop_Send, "m_isGhost", 1);
    FireSpawn(g_iBob);
    SPTest_AssertEquals(sent, RIPExtFake_RequestCount(), "a ghost has not spawned yet");
}

public void Test_KnowsTheTankOfBothGames()
{
    SetupL4d();
    char name[32];
    SetEntProp(g_iBob, Prop_Send, "m_zombieClass", g_bL4d2 ? 8 : 5);
    Nodex_L4dInfectedName(g_iBob, name, sizeof(name));
    SPTest_AssertStrEquals("tank", name);
}

public void Test_ReportsKillsOfPlayers()
{
    SetupL4d();
    Event event = DeathEvent(g_iBob, g_iAlice, "autoshotgun");
    event.SetBool("headshot", true);
    event.Fire();
    AssertEvent(-1, "kill", "{\"attacker\": " ... ALICE... ", \"victim\": " ... BOB... ", \"weapon\": \"autoshotgun\", \"attributes\": {\"headshot\": true}}");
}

public void Test_NamesTheMeleeWeaponOfAKill()
{
    SetupL4d();
    SkipUnlessL4d2();
    int katana = GiveSlotWeapon(g_iAlice, "weapon_melee", 1);
    SetEntPropString(katana, Prop_Data, "m_strMapSetScriptName", "katana");
    DeathEvent(g_iBob, g_iAlice, "melee").Fire();
    AssertBodyContains(-1, "\"weapon\": \"melee\", \"attributes\": {\"melee\": \"katana\"}");
}

public void Test_ReportsKillsByAndOfTheWitch()
{
    SetupL4d();
    int  witch = SPTest_CreateEntity("witch");
    char actor[96], expected[512];
    SetEntProp(witch, Prop_Data, "m_iTeamNum", 3);
    FormatEx(actor, sizeof(actor), "{\"entity\": \"%d\", \"class\": \"witch\"}", EntIndexToEntRef(witch));

    Event event = DeathEvent(g_iAlice, 0, "witch");
    event.SetInt("attackerentid", witch);
    event.Fire();
    FormatEx(expected, sizeof(expected), "{\"attacker\": %s, \"victim\": %s, \"weapon\": \"witch\"}", actor, ALICE);
    AssertEvent(-1, "kill", expected);
    Drain();

    event = DeathEvent(0, g_iAlice, "rifle");
    event.SetInt("entityid", witch);
    event.Fire();
    FormatEx(expected, sizeof(expected), "{\"attacker\": %s, \"victim\": %s, \"weapon\": \"rifle\"}", ALICE, actor);
    AssertEvent(-1, "kill", expected);
}

public void Test_IgnoresTheDeathsOfCommonInfected()
{
    SetupL4d();
    int   sent  = RIPExtFake_RequestCount();
    Event event = DeathEvent(0, g_iAlice, "rifle");
    event.SetInt("entityid", SPTest_CreateEntity("infected"));
    event.Fire();
    SPTest_AssertEquals(sent, RIPExtFake_RequestCount());
}

public void Test_CreditsNobodyForFire()
{
    SetupL4d();
    Event event = DeathEvent(g_iAlice, 0, "inferno");
    event.SetInt("attackerentid", SPTest_CreateEntity("inferno"));
    event.Fire();
    AssertEvent(-1, "kill", "{\"victim\": " ... ALICE... ", \"weapon\": \"inferno\"}");
}

public void Test_ReportsSurvivorsGoingDownAndHelpedUp()
{
    SetupL4d();
    Event event = IncapacitatedEvent(g_iAlice);
    event.SetInt("attacker", GetClientUserId(g_iBob));
    event.SetString("weapon", "hunter_claw");
    event.Fire();
    AssertGameEvent("player_incapacitated", "{\"player\": " ... ALICE... ", \"attacker\": " ... BOB... ", \"weapon\": \"hunter_claw\"}");
    Drain();

    int sent = RIPExtFake_RequestCount();
    IncapacitatedEvent(g_iBob).Fire();
    SPTest_AssertEquals(sent, RIPExtFake_RequestCount(), "a Tank that dies");

    FireHelped("revive_success", g_iBob, g_iAlice);
    AssertGameEvent("player_revived", "{\"player\": " ... ALICE... ", \"by\": " ... BOB... "}");
}

public void Test_ReportsADefibrillator()
{
    SetupL4d();
    SkipUnlessL4d2();
    FireHelped("defibrillator_used", g_iBob, g_iAlice);
    AssertEvent(-1, "left4dead2:survivor_defibrillated", "{\"player\": " ... ALICE... ", \"by\": " ... BOB... "}");
}

public void Test_CountsAttempts()
{
    SetupL4d();
    StartL4dRound();
    AssertEvent(-1, "round_started", "{\"round\": 1}");

    // The game sends both when everyone is down.
    Fire("round_end");
    Fire("mission_lost");
    SPTest_Wait(2);
    AssertEvent(-1, "round_ended", "{\"round\": 1, \"winner\": \"3\", \"reason\": \"survivors_dead\"}");
    Drain();
    Fire("round_end");
    SPTest_Wait(2);
    SPTest_AssertEquals(1, CountEvents("round_ended"), "the second one is about the same round");

    StartL4dRound();
    AssertEvent(-1, "round_started", "{\"round\": 2}");
    Fire("map_transition");
    SPTest_Wait(2);
    AssertEvent(-1, "round_ended", "{\"round\": 2, \"winner\": \"2\", \"reason\": \"safe_room_reached\"}");
}

public void Test_CountsARoundThatStartsBeforeTheMap()
{
    SetupL4d();
    StartL4dRound();
    OnMapEnd();
    Fire("round_start");
    SPTest_Wait(2);
    OnMapStart();
    SPTest_Wait(2);
    SPTest_AssertEquals(1, Nodex_CurrentRound());
}

public void Test_ReportsARoundDecidedAsTheMapEnds()
{
    SetupL4d();
    StartL4dRound();
    Fire("finale_win");
    OnMapEnd();
    Drain();
    AssertEvent(-2, "round_ended", "{\"round\": 1, \"winner\": \"2\", \"reason\": \"finale_won\"}");
}

public void Test_ReportsTheInventoriesOfSurvivorsOnly()
{
    SetupL4d();
    SetAlive(g_iAlice, 100);
    SetAlive(g_iBob, 250);
    GiveSlotWeapon(g_iAlice, "weapon_autoshotgun", 0, 10, 6);
    GiveSlotWeapon(g_iAlice, "weapon_pistol", 1, 15, 1);
    GiveSlotWeapon(g_iAlice, "weapon_first_aid_kit", 3);
    SetEntProp(g_iAlice, Prop_Send, "m_iAmmo", 128, _, 6);
    GiveSlotWeapon(g_iBob, "weapon_hunter_claw", 0);

    SPTest_Advance(1.1);
    Drain();
    SPTest_AssertEquals(1, CountEvents("player_inventory"));
    AssertBodyContains(-1, "\"name\": \"Alice\"");
    AssertBodyContains(-1, "\"items\": [{\"slot\": \"primary\", \"class\": \"weapon_autoshotgun\", \"attributes\": {\"clip\": 10, \"ammo\": 128}}, {\"slot\": \"secondary\", \"class\": \"weapon_pistol\"}, {\"slot\": \"medical\", \"class\": \"weapon_first_aid_kit\"}]");
}

public void Test_ShowsTheWorld()
{
    SetupL4d();
    SPTest_GameConVar("mp_gamemode", "versus");
    StartL4dRound();
    g_bWorldSending = false;
    SetAlive(g_iAlice, 100);
    SetAlive(g_iBob, 250);
    SetEntProp(g_iBob, Prop_Send, "m_isGhost", 1);

    Tick();
    AssertBodyContains(-1, "{\"map\": \"itemtest\", \"mode\": \"versus\", \"teams\": {\"2\": {\"name\": \"Survivors\", \"color\": \"#6f9fc8\"}, \"3\": {\"name\": \"Infected\", \"color\": \"#b04a3a\"}}, \"round\": {\"number\": 1, \"state\": \"running\"}");
    AssertBodyContains(-1, "\"attributes\": {\"survivor\": \"zoey\"}");
    AssertBodyContains(-1, "\"attributes\": {\"infected\": \"hunter\", \"ghost\": true}");
    Drain();

    SetAlive(g_iAlice, 300);
    SetEntProp(g_iAlice, Prop_Send, "m_isIncapacitated", 1);
    SetEntProp(g_iBob, Prop_Send, "m_isGhost", 0);
    Tick();
    AssertWorld("PATCH", "{\"entities\": {\"-2147483647\": {\"health\": 300, \"attributes\": {\"incapacitated\": true}}, \"-2147483646\": {\"attributes\": {\"ghost\": null}}}}");
}

public void Test_ShowsTheInfected()
{
    SetupL4d();
    g_bWorldSending = false;
    Tick();
    AssertBodyContains(-1, "\"state\": \"waiting\"");
    Drain();

    int witch  = SPTest_CreateEntity("witch");
    int common = SPTest_CreateEntity("infected");
    SetEntProp(witch, Prop_Data, "m_iHealth", 1000);
    SetEntProp(witch, Prop_Data, "m_iMaxHealth", 1000);
    SetEntProp(common, Prop_Data, "m_iHealth", 50);
    SetEntProp(common, Prop_Data, "m_iTeamNum", 3);
    Tick();
    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": {\"kind\": \"npc\", \"class\": \"witch\", \"position\": [0, 0, 0], \"yaw\": 0, \"alive\": true, \"health\": 1000, \"max_health\": 1000}, \"%d\": {\"kind\": \"npc\", \"class\": \"infected\", \"position\": [0, 0, 0], \"alive\": true}}}", EntIndexToEntRef(witch), EntIndexToEntRef(common));
    AssertWorld("PATCH", expected);
    Drain();

    SetEntProp(common, Prop_Data, "m_iHealth", 0);
    Tick();
    FormatEx(expected, sizeof(expected), "{\"entities\": {\"%d\": null}}", EntIndexToEntRef(common));
    AssertWorld("PATCH", expected);
}
