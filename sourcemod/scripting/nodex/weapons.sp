// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Weapons in the games where a player can hold several in one slot: Counter-Strike and Day of Defeat. They name a weapon
 * by its class without "weapon_", as in their own kill events.
 */

#if defined _nodex_weapons_included
    #endinput
#endif
#define _nodex_weapons_included

// The weapons of Global Offensive that share the class of another, by item number. Its kill event tells them apart.
int  g_iVariantItems[]     = { 23, 60, 61, 63, 64 };
char g_sVariantWeapons[][] = { "mp5sd", "m4a1_silencer", "usp_silencer", "cz75a", "revolver" };

/**
 * Writes the name of weapon.
 */
void Nodex_WeaponName(int weapon, char[] name, int maxlen)
{
    if (StrEqual(g_Game.id, "csgo"))
    {
        int item = GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex");
        for (int i = 0; i < sizeof(g_iVariantItems); i++)
        {
            if (g_iVariantItems[i] == item)
            {
                strcopy(name, maxlen, g_sVariantWeapons[i]);
                return;
            }
        }
    }

    char classname[64];
    GetEntityClassname(weapon, classname, sizeof(classname));
    strcopy(name, maxlen, classname[StrContains(classname, "weapon_") == 0 ? 7 : 0]);
}

/**
 * Adds everything client holds to items. grenades are the names of what is thrown, or fired from a rifle, which is counted
 * instead of loaded.
 */
void Nodex_AddWeapons(int client, JSONArray items, const char[][] grenades, int grenadeCount)
{
    int primary   = GetPlayerWeaponSlot(client, 0);
    int secondary = GetPlayerWeaponSlot(client, 1);
    int melee     = GetPlayerWeaponSlot(client, 2);

    Nodex_AddGun(client, items, "primary", primary);
    Nodex_AddGun(client, items, "secondary", secondary);
    if (melee != -1)
    {
        Nodex_AddItem(items, "melee", melee);
    }

    // The game gives only the first weapon of a slot, and grenades share one.
    int  count = GetEntPropArraySize(client, Prop_Send, "m_hMyWeapons");
    char name[64];
    for (int i = 0; i < count; i++)
    {
        int weapon = GetEntPropEnt(client, Prop_Send, "m_hMyWeapons", i);
        if (weapon == -1 || weapon == primary || weapon == secondary || weapon == melee)
        {
            continue;
        }

        Nodex_WeaponName(weapon, name, sizeof(name));

        bool grenade;
        for (int j = 0; j < grenadeCount && !grenade; j++)
        {
            grenade = StrEqual(name, grenades[j]);
        }

        Nodex_AddItem(items, grenade ? "grenade" : "equipment", weapon, grenade ? Nodex_Ammunition(client, weapon) : 0);
    }
}

void Nodex_AddGun(int client, JSONArray items, const char[] slot, int weapon)
{
    if (weapon == -1)
    {
        return;
    }

    JSONObject attributes = new JSONObject();
    Nodex_SetAmmunition(attributes, client, weapon);
    Nodex_AddItem(items, slot, weapon, _, attributes);
}

/**
 * Adds weapon to items. count is left out when it is 0. attributes is optional, and owned by this function.
 */
void Nodex_AddItem(JSONArray items, const char[] slot, int weapon, int count = 0, JSONObject attributes = null)
{
    char name[64];
    Nodex_WeaponName(weapon, name, sizeof(name));

    JSONObject item = new JSONObject();
    item.SetString("slot", slot);
    item.SetString("class", name);
    if (count > 0)
    {
        item.SetInt("count", count);
    }
    if (attributes != null && attributes.Size > 0)
    {
        item.Set("attributes", attributes);
    }
    delete attributes;

    items.Push(item);
    delete item;
}

/**
 * Adds what is loaded in weapon, and what client carries besides it.
 */
void Nodex_SetAmmunition(JSONObject attributes, int client, int weapon)
{
    // Weapons that are not loaded, such as a knife, have -1, which is 255 where the property is a byte.
    int clip = GetEntProp(weapon, Prop_Send, "m_iClip1");
    if (clip >= 0 && clip != 255)
    {
        attributes.SetInt("clip", clip);
    }

    int ammo = Nodex_Ammunition(client, weapon);
    if (ammo >= 0)
    {
        attributes.SetInt("ammo", ammo);
    }
}

/**
 * Returns how much ammunition of weapon client carries besides what is loaded, or -1 when it uses none.
 */
int Nodex_Ammunition(int client, int weapon)
{
    int type = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
    if (type < 0 || type == 255)
    {
        return -1;
    }

    // Global Offensive keeps the ammunition of guns in the gun, and only that of grenades with the player.
    if (StrEqual(g_Game.id, "csgo"))
    {
        int reserve = GetEntProp(weapon, Prop_Send, "m_iPrimaryReserveAmmoCount");
        if (reserve > 0)
        {
            return reserve;
        }
    }

    return GetEntProp(client, Prop_Send, "m_iAmmo", _, type);
}
