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

// The last inventory reported of each client, whose it was and when.
char  g_sInventory[MAXPLAYERS + 1][4096];
int   g_iInventoryUserId[MAXPLAYERS + 1];
float g_flInventoryTime[MAXPLAYERS + 1];

void  Nodex_InventoryStart()
{
    if (g_Game.items == INVALID_FUNCTION)
    {
        return;
    }

    Nodex_Produce("player_inventory");
    CreateTimer(NODEX_INVENTORY_CHECK_SECONDS, Nodex_OnInventoryTimer, _, TIMER_REPEAT);
}

public Action Nodex_OnInventoryTimer(Handle timer)
{
    // GetGameTime starts over on every map.
    float now = GetTickedTime();

    for (int client = 1; client <= MaxClients; client++)
    {
        // The dead hold nothing worth telling: the next spawn does.
        if (g_iUserId[client] == 0 || !Nodex_IsPlayer(client) || !Nodex_IsReported(client) || !IsPlayerAlive(client))
        {
            continue;
        }

        bool known = g_iInventoryUserId[client] == g_iUserId[client];
        if (known && now - g_flInventoryTime[client] < NODEX_INVENTORY_REPORT_SECONDS)
        {
            continue;
        }

        JSONArray items = new JSONArray();
        Call_StartFunction(null, g_Game.items);
        Call_PushCell(client);
        Call_PushCell(items);
        Call_Finish();

        char inventory[sizeof(g_sInventory[])];
        items.ToString(inventory, sizeof(inventory), JSON_COMPACT);

        if (!known || !StrEqual(inventory, g_sInventory[client]))
        {
            strcopy(g_sInventory[client], sizeof(g_sInventory[]), inventory);
            g_iInventoryUserId[client] = g_iUserId[client];
            g_flInventoryTime[client]  = now;

            JSONObject payload         = new JSONObject();
            Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, false));
            payload.Set("items", items);
            Nodex_SendEvent("player_inventory", payload);
        }

        delete items;
    }

    return Plugin_Continue;
}
