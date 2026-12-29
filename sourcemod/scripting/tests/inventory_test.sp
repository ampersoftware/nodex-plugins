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
