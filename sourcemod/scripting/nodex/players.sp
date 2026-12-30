// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Who is on the server: players joining, leaving, changing team and spawning, and how anyone is described in an event.
 */

#if defined _nodex_players_included
    #endinput
#endif
#define _nodex_players_included

// Room for a SteamID64.
#define MAX_ID_LENGTH 32

// The players whose join was reported, by client index: their userid (0 for none), name, SteamID64 and team.
// A userid survives a map change, so a player reconnecting into the next map is not reported again.
int  g_iUserId[MAXPLAYERS + 1];
char g_sName[MAXPLAYERS + 1][MAX_NAME_LENGTH];
char g_sId[MAXPLAYERS + 1][MAX_ID_LENGTH];
int  g_iTeam[MAXPLAYERS + 1];

void Nodex_PlayersStart()
{
    Nodex_Produce("player_joined");
    Nodex_HookGameEvent("player_disconnect", Nodex_OnPlayerDisconnect, "player_left");
    Nodex_HookGameEvent("player_team", Nodex_OnPlayerTeam, "team_changed");
    Nodex_HookGameEvent("player_spawn", Nodex_OnPlayerSpawn, "player_spawned");

    // After a reload the players in game are listed in reporter_started: remember them so their leave is reported,
    // without reporting their join a second time.
    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsClientInGame(client) && IsClientAuthorized(client) && !IsFakeClient(client))
        {
            Nodex_RememberPlayer(client);
        }
    }
}

public void OnClientPostAdminCheck(int client)
{
    if (IsFakeClient(client) || Nodex_IsReported(client))
    {
        return;
    }

    Nodex_RememberPlayer(client);

    JSONObject payload = new JSONObject();
    Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, false));
    Nodex_SendEvent("player_joined", payload);
}

public void Nodex_OnPlayerDisconnect(Event event, const char[] name, bool dontBroadcast)
{
    int client = Nodex_FindReportedClient(event.GetInt("userid"));
    if (client == 0)
    {
        return;
    }

    Nodex_RefreshPlayer(client);

    char playerName[MAX_NAME_LENGTH];
    event.GetString("name", playerName, sizeof(playerName));
    if (playerName[0] != '\0')
    {
        strcopy(g_sName[client], sizeof(g_sName[]), playerName);
    }

    JSONObject payload = new JSONObject();
    Nodex_SetOwned(payload, "player", Nodex_Actor(0, g_sId[client], g_sName[client], g_iTeam[client], false));

    // Such as "Disconnect by user.", a kick or a timeout. The game may send a localization token such as
    // "#TF_Idle_kicked", which is passed on as it is.
    char reason[128];
    event.GetString("reason", reason, sizeof(reason));
    TrimString(reason);
    Nodex_SetNonEmptyString(payload, "reason", reason);

    Nodex_SendEvent("player_left", payload);
    Nodex_ForgetPlayer(client);
}

public void Nodex_OnPlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    // Leaving the server also takes a player off their team, which player_left already says.
    int client = Nodex_FindReportedClient(event.GetInt("userid"));
    if (client == 0 || event.GetBool("disconnect"))
    {
        return;
    }

    int team     = event.GetInt("team");
    int previous = event.GetInt("oldteam");
    if (team == previous)
    {
        return;
    }

    // The game sends the event before it moves the player, so the new team is only in the event.
    Nodex_RefreshPlayer(client);
    g_iTeam[client]    = team;

    JSONObject payload = new JSONObject();
    Nodex_SetOwned(payload, "player", Nodex_Actor(0, g_sId[client], g_sName[client], team, false));
    Nodex_SetId(payload, "team", team);
    Nodex_SetTeam(payload, "previous", previous);
    Nodex_SendEvent("team_changed", payload);
}

public void Nodex_OnPlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    int client = Nodex_PlayerOfUserId(event.GetInt("userid"));
    if (client == 0)
    {
        return;
    }

    JSONObject attributes = new JSONObject();
    if (g_Game.spawned != INVALID_FUNCTION)
    {
        bool report;
        Call_StartFunction(null, g_Game.spawned);
        Call_PushCell(client);
        Call_PushCell(attributes);
        Call_Finish(report);

        if (!report)
        {
            delete attributes;
            return;
        }
    }

    JSONObject payload = new JSONObject();
    Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, true));
    Nodex_SetNonEmptyObject(payload, "attributes", attributes);
    Nodex_SendEvent("player_spawned", payload);
}

/**
 * Whether client is someone who plays, person or bot. SourceTV and Replay are clients too.
 */
bool Nodex_IsPlayer(int client)
{
    return client >= 1 && client <= MaxClients && IsClientInGame(client) && !IsClientSourceTV(client) && !IsClientReplay(client);
}

/**
 * Returns the player or bot of userId, or 0 when there is none. Events have 0 or -1 for nobody.
 */
int Nodex_PlayerOfUserId(int userId)
{
    int client = userId > 0 ? GetClientOfUserId(userId) : 0;
    return Nodex_IsPlayer(client) ? client : 0;
}

/**
 * Whether client is a player whose join was reported. Never true for bots and the server console.
 */
bool Nodex_IsReported(int client)
{
    return client >= 1 && client <= MaxClients && g_iUserId[client] != 0 && g_iUserId[client] == GetClientUserId(client);
}

/**
 * Records client as a player whose join was reported.
 */
void Nodex_RememberPlayer(int client)
{
    g_iUserId[client] = GetClientUserId(client);
    g_sId[client][0]  = '\0';
    Nodex_RefreshPlayer(client);
}

/**
 * Reads what may have changed about a reported player: their name and team, and their id if Steam had not validated it.
 */
void Nodex_RefreshPlayer(int client)
{
    if (!IsClientConnected(client) || GetClientUserId(client) != g_iUserId[client])
    {
        return;
    }

    GetClientName(client, g_sName[client], sizeof(g_sName[]));

    if (IsClientInGame(client))
    {
        g_iTeam[client] = GetClientTeam(client);
    }
    if (g_sId[client][0] == '\0')
    {
        Nodex_GetPlayerId(client, g_sId[client], sizeof(g_sId[]));
    }
}

void Nodex_ForgetPlayer(int client)
{
    g_iUserId[client]  = 0;
    g_sName[client][0] = '\0';
    g_sId[client][0]   = '\0';
    g_iTeam[client]    = 0;
}

/**
 * Returns the client the player of userid was reported in, or 0 when their join was not reported.
 */
int Nodex_FindReportedClient(int userId)
{
    for (int client = 1; userId != 0 && client <= MaxClients; client++)
    {
        if (g_iUserId[client] == userId)
        {
            return client;
        }
    }

    return 0;
}

/**
 * Writes the SteamID64 of client, or nothing for a bot and until Steam validated the player.
 */
void Nodex_GetPlayerId(int client, char[] buffer, int maxlen)
{
    if (IsFakeClient(client) || !GetClientAuthId(client, AuthId_SteamID64, buffer, maxlen, true))
    {
        buffer[0] = '\0';
    }
}

/**
 * Describes a player or bot. withEntity links them to their marker in the world, and is left out where the body doesn't
 * matter, such as in chat.
 */
JSONObject Nodex_PlayerActor(int client, bool withEntity)
{
    char name[MAX_NAME_LENGTH];
    GetClientName(client, name, sizeof(name));

    char id[MAX_ID_LENGTH];
    Nodex_GetPlayerId(client, id, sizeof(id));

    int team = IsClientInGame(client) ? GetClientTeam(client) : 0;
    return Nodex_Actor(withEntity ? client : 0, id, name, team, IsFakeClient(client));
}

/**
 * Describes a player from its parts. entity is 0 to leave it out, as are an empty id and team 0.
 */
JSONObject Nodex_Actor(int entity, const char[] id, const char[] name, int team, bool bot)
{
    JSONObject actor = new JSONObject();
    if (entity != 0)
    {
        Nodex_SetId(actor, "entity", Nodex_EntityKey(entity));
        actor.SetString("class", "player");
    }
    Nodex_SetNonEmptyString(actor, "id", id);
    actor.SetString("name", name);
    Nodex_SetTeam(actor, "team", team);
    if (bot)
    {
        actor.SetBool("bot", true);
    }

    return actor;
}

/**
 * Describes a creature or anything else that is not a player.
 */
JSONObject Nodex_EntityActor(int entity)
{
    char classname[64];
    GetEntityClassname(entity, classname, sizeof(classname));

    JSONObject actor = new JSONObject();
    Nodex_SetId(actor, "entity", Nodex_EntityKey(entity));
    actor.SetString("class", classname);

    Nodex_SetTeam(actor, "team", Nodex_EntityTeam(entity));

    return actor;
}

/**
 * Adds the player of userId to payload under key. Returns false, and adds nothing, when there is none.
 */
bool Nodex_SetPlayer(JSONObject payload, const char[] key, int userId)
{
    int client = Nodex_PlayerOfUserId(userId);
    if (client == 0)
    {
        return false;
    }

    Nodex_SetOwned(payload, key, Nodex_PlayerActor(client, true));
    return true;
}

/**
 * Adds actor to actors, taking ownership of actor.
 */
void Nodex_PushActor(JSONArray actors, JSONObject actor)
{
    actors.Push(actor);
    delete actor;
}

/**
 * The key of entity in events and in the world: its reference, which includes a serial number, because the engine reuses
 * bare indexes. Entities without an index are already given as a reference.
 */
int Nodex_EntityKey(int entity)
{
    return entity < 0 ? entity : EntIndexToEntRef(entity);
}

int Nodex_EntityTeam(int entity)
{
    return HasEntProp(entity, Prop_Data, "m_iTeamNum") ? GetEntProp(entity, Prop_Data, "m_iTeamNum") : 0;
}

/**
 * Adds the name the game's own event has for what killed.
 */
void Nodex_SetWeapon(JSONObject payload, Event event)
{
    char weapon[64];
    event.GetString("weapon", weapon, sizeof(weapon));
    Nodex_SetNonEmptyString(payload, "weapon", weapon);
}

/**
 * Returns the players in the cappers of a capture event, in which each character is a client index.
 */
JSONArray Nodex_Cappers(Event event)
{
    char cappers[MAXPLAYERS + 1];
    event.GetString("cappers", cappers, sizeof(cappers));

    JSONArray players = new JSONArray();
    for (int i = 0; cappers[i] != '\0'; i++)
    {
        if (Nodex_IsPlayer(cappers[i]))
        {
            Nodex_PushActor(players, Nodex_PlayerActor(cappers[i], true));
        }
    }

    return players;
}

/**
 * Returns the payload of a kill from the player_death event in which victim died: the attacker, the victim, the assister
 * in games that have one, and the weapon.
 */
JSONObject Nodex_KillPayload(Event event, int victim)
{
    JSONObject payload = new JSONObject();
    Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker"));
    Nodex_SetOwned(payload, "victim", Nodex_PlayerActor(victim, true));

    // What an event doesn't have reads as 0.
    int assister = Nodex_PlayerOfUserId(event.GetInt("assister"));
    if (assister != 0)
    {
        JSONArray assisters = new JSONArray();
        Nodex_PushOwned(assisters, Nodex_PlayerActor(assister, true));
        Nodex_SetOwned(payload, "assisters", assisters);
    }

    Nodex_SetWeapon(payload, event);
    return payload;
}
