// Copyright (c) 2026 Amper Software S.R.L.

// What players hold. Runs on Team Fortress 2's items.

#include "../nodex.sp"
#include "testing.sp"

int GiveWeapon(int client, const char[] classname, int item, int slot)
{
    SPTest_DefineItem(item, slot);
    int weapon = SPTest_CreateEntity(classname);
    SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", item);
    EquipPlayerWeapon(client, weapon);
    return weapon;
}

public void Test_ReportsAnInventoryWhenItChangesAndNotTooOften()
{
    Setup();
    SetAlive(g_iAlice, 200);
    GiveWeapon(g_iAlice, "tf_weapon_rocketlauncher", 18, 0);

    SPTest_Advance(1.1);
    AssertEvent(-1, "player_inventory", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\", \"team\": \"2\"}, \"items\": [{\"slot\": \"primary\", \"class\": \"tf_weapon_rocketlauncher\", \"attributes\": {\"item\": 18}}]}");
    Drain();

    SPTest_Advance(15.0);
    SPTest_AssertEquals(1, CountEvents("player_inventory"), "nothing changed");

    GiveWeapon(g_iAlice, "tf_weapon_shovel", 6, 2);
    SPTest_Advance(1.1);
    Drain();
    SPTest_AssertEquals(2, CountEvents("player_inventory"), "it changed");
    AssertBodyContains(-1, "\"slot\": \"melee\"");

    GiveWeapon(g_iAlice, "tf_weapon_shotgun_soldier", 10, 1);
    SPTest_Advance(5.0);
    SPTest_AssertEquals(2, CountEvents("player_inventory"), "too soon");
    SPTest_Advance(6.0);
    SPTest_AssertEquals(3, CountEvents("player_inventory"), "after ten seconds");
}

public void Test_IgnoresTheInventoriesOfTheDeadAndOfBots()
{
    Setup();
    SetAlive(g_iAlice, 0);
    SetAlive(g_iBob, 0);
    int bot = ConnectRobot("Bot");
    SetAlive(bot, 125);
    GiveWeapon(bot, "tf_weapon_scattergun", 13, 0);

    SPTest_Advance(2.0);
    Drain();

    SPTest_AssertEquals(0, CountEvents("player_inventory"));
}

public void Test_ReportsTheSameInventoryOfAnotherPlayerInTheSlot()
{
    Setup();
    SetAlive(g_iAlice, 200);
    SetAlive(g_iBob, 0);
    SPTest_Advance(1.1);
    Drain();
    SPTest_AssertEquals(1, CountEvents("player_inventory"));

    int userId = GetClientUserId(g_iAlice);
    SPTest_DisconnectClient(g_iAlice);
    FirePlayerDisconnect(userId, "Alice");
    int carol = ConnectPlayer("Carol", 3);
    SPTest_AssertEquals(g_iAlice, carol, "Carol takes Alice's slot");
    SetAlive(carol, 200);
    SPTest_Advance(1.1);
    Drain();

    SPTest_AssertEquals(2, CountEvents("player_inventory"));
    AssertBodyContains(-1, "\"name\": \"Carol\"");
}
