// Copyright (c) 2026 Amper Software S.R.L.

/**
 * What players hold. The game's adapter lists the items, this file decides when to report them.
 *
 * Inventories are compared instead of hooked, because games have many ways to change one and no event for most of them.
 */

#if defined _nodex_inventory_included
    #endinput
#endif
#define _nodex_inventory_included

// How often inventories are looked at, and how often one player's is reported at most.
#define NODEX_INVENTORY_CHECK_SECONDS  1.0
#define NODEX_INVENTORY_REPORT_SECONDS 10.0

// The last inventory reported of each client, without its ammunition, whose it was and when.
char  g_sInventory[MAXPLAYERS + 1][4096];
int   g_iInventoryUserId[MAXPLAYERS + 1];
float g_flInventoryTime[MAXPLAYERS + 1];

void Nodex_InventoryStart()
{
    if (g_Game.listItems == INVALID_FUNCTION)
    {
        return;
    }

    Nodex_Produce("player_inventory");
    CreateTimer(NODEX_INVENTORY_CHECK_SECONDS, Nodex_OnInventoryTimer, _, TIMER_REPEAT);
}

public Action Nodex_OnInventoryTimer(Handle timer)
{
    for (int client = 1; client <= MaxClients; client++)
    {
        // The dead hold nothing worth telling: the next spawn does.
        if (Nodex_IsPlayer(client) && Nodex_IsReported(client) && IsPlayerAlive(client))
        {
            Nodex_CheckInventory(client);
        }
    }

    return Plugin_Continue;
}

/**
 * Reports what client holds, if it changed and the last report was long enough ago.
 */
void Nodex_CheckInventory(int client)
{
    // GetGameTime starts over on every map.
    float now   = GetTickedTime();
    bool  known = g_iInventoryUserId[client] == g_iUserId[client];
    if (known && now - g_flInventoryTime[client] < NODEX_INVENTORY_REPORT_SECONDS)
    {
        return;
    }

    JSONArray items = new JSONArray();
    bool      canHold;
    Call_StartFunction(null, g_Game.listItems);
    Call_PushCell(client);
    Call_PushCell(items);
    Call_Finish(canHold);
    if (!canHold)
    {
        delete items;
        return;
    }

    char inventory[sizeof(g_sInventory[])];
    items.ToString(inventory, sizeof(inventory), JSON_COMPACT);
    Nodex_RemoveAmmunition(inventory, sizeof(inventory));
    if (known && StrEqual(inventory, g_sInventory[client]))
    {
        delete items;
        return;
    }

    strcopy(g_sInventory[client], sizeof(g_sInventory[]), inventory);
    g_iInventoryUserId[client] = g_iUserId[client];
    g_flInventoryTime[client]  = now;

    JSONObject payload = new JSONObject();
    Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, false));
    Nodex_SetOwned(payload, "items", items);
    Nodex_SendEvent("player_inventory", payload);
}

/**
 * Adds an item to items, for the game's adapter. count is left out when it is 0. attributes is optional, and owned by this
 * function.
 */
void Nodex_AddItem(JSONArray items, const char[] slot, const char[] class, int count = 0, JSONObject attributes = null)
{
    JSONObject item = new JSONObject();
    item.SetString("slot", slot);
    item.SetString("class", class);
    if (count > 0)
    {
        item.SetInt("count", count);
    }
    Nodex_SetNonEmptyObject(item, "attributes", attributes);
    Nodex_PushOwned(items, item);
}

/**
 * Removes the ammunition from the items in inventory, since shooting and reloading don't change what a player holds.
 */
void Nodex_RemoveAmmunition(char[] inventory, int maxlen)
{
    // The objects of the original are shared with the payload, so a copy is changed.
    JSONArray items = JSONArray.FromString(inventory);
    if (items == null)
    {
        return;
    }

    for (int i = 0; i < items.Length; i++)
    {
        JSONObject item = view_as<JSONObject>(items.Get(i));
        if (item.HasKey("attributes"))
        {
            JSONObject attributes = view_as<JSONObject>(item.Get("attributes"));
            attributes.Remove("clip");
            attributes.Remove("ammo");
            delete attributes;
        }
        delete item;
    }

    items.ToString(inventory, maxlen, JSON_COMPACT);
    delete items;
}
