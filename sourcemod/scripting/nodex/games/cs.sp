// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Counter-Strike: Source and Counter-Strike: Global Offensive, which differ in little.
 *
 * Only properties and events are used, not the cstrike extension, because the same plugin runs in every game.
 */

#if defined _nodex_cs_included
    #endinput
#endif
#define _nodex_cs_included

#define CS_TERRORISTS         2
#define CS_COUNTER_TERRORISTS 3

char g_sCsGrenades[][] = {
    "hegrenade",
    "flashbang",
    "smokegrenade",
    "molotov",
    "incgrenade",
    "decoy",
    "tagrenade",
    "snowball"
};

char g_sCsProjectiles[][] = {
    "hegrenade_projectile",
    "flashbang_projectile",
    "smokegrenade_projectile",
    "molotov_projectile",
    "decoy_projectile",
    // The fire a molotov leaves.
    "inferno"
};

bool g_bCsGo;
int  g_iCsWeapon;

// The letter of the site the bomb was planted at in this round, empty when it wasn't or is not known.
char g_sCsSite[2];
// The map on which the last round was decided and the next one has not started.
int  g_iCsDecidedMap = -1;

/**
 * Sets up what only Counter-Strike has.
 */
void Nodex_CsStart()
{
    g_bCsGo        = StrEqual(g_Game.id, "csgo");
    g_Game.spawned = Nodex_CsSpawned;
    g_Game.items   = Nodex_CsItems;
    g_Game.world   = Nodex_CsWorld;
    g_Game.score   = Nodex_CsScore;
    g_Game.player  = Nodex_CsPlayer;
    if (g_bCsGo)
    {
        g_Game.mode = Nodex_CsMode;
    }

    Nodex_RoundsStart();
    Nodex_HookGameEvent("round_start", Nodex_OnCsRoundStart);
    Nodex_HookGameEvent("round_end", Nodex_OnCsRoundEnd);
    Nodex_HookGameEvent("player_death", Nodex_OnCsPlayerDeath, "kill");

    char type[64];
    Nodex_GameType("bomb_planted", type, sizeof(type));
    Nodex_HookGameEvent("bomb_planted", Nodex_OnCsBombPlanted, type);
    Nodex_GameType("bomb_defused", type, sizeof(type));
    Nodex_HookGameEvent("bomb_defused", Nodex_OnCsBombDefused, type);
    Nodex_GameType("bomb_exploded", type, sizeof(type));
    Nodex_HookGameEvent("bomb_exploded", Nodex_OnCsBombExploded, type);

    g_iCsWeapon = Nodex_AddEntityAttribute("weapon", NodexField_Text);

    Nodex_TrackClass("planted_c4", NodexKind_Objective, Nodex_CsBomb);
    Nodex_TrackClass("hostage_entity", NodexKind_Npc, Nodex_CsHostage);
    for (int i = 0; i < sizeof(g_sCsProjectiles); i++)
    {
        Nodex_TrackClass(g_sCsProjectiles[i], NodexKind_Projectile, Nodex_CollectPlain);
    }
}

/**
 * Writes the mode by the names of the game's gamemodes.txt.
 */
void Nodex_CsMode(char[] mode, int maxlen)
{
    ConVar typeCvar = FindConVar("game_type");
    ConVar modeCvar = FindConVar("game_mode");
    if (typeCvar == null || modeCvar == null)
    {
        return;
    }

    switch (typeCvar.IntValue * 10 + modeCvar.IntValue)
    {
        case 0:
        {
            strcopy(mode, maxlen, "casual");
        }
        case 1:
        {
            strcopy(mode, maxlen, "competitive");
        }
        case 2:
        {
            strcopy(mode, maxlen, "scrimcomp2v2");
        }
        case 10:
        {
            strcopy(mode, maxlen, "gungameprogressive");
        }
        case 11:
        {
            strcopy(mode, maxlen, "gungametrbomb");
        }
        case 12:
        {
            strcopy(mode, maxlen, "deathmatch");
        }
        case 20:
        {
            strcopy(mode, maxlen, "training");
        }
        case 30:
        {
            strcopy(mode, maxlen, "custom");
        }
        case 40:
        {
            strcopy(mode, maxlen, "cooperative");
        }
        case 41:
        {
            strcopy(mode, maxlen, "coopmission");
        }
        case 60:
        {
            strcopy(mode, maxlen, "survival");
        }
    }
}

bool Nodex_CsIsWarmup()
{
    return g_bCsGo && GameRules_GetProp("m_bWarmupPeriod") != 0;
}

int Nodex_CsScore(int team)
{
    return GetTeamScore(team);
}

// ---------------------------------------------------------------------------------------------------------------------
// Players
bool Nodex_CsSpawned(int client, JSONObject attributes)
{
    // The game also spawns players who have yet to choose a team.
    return GetClientTeam(client) >= CS_TERRORISTS;
}

bool Nodex_CsItems(int client, JSONArray items)
{
    Nodex_AddWeapons(client, items, g_sCsGrenades, sizeof(g_sCsGrenades));
    return true;
}

public void Nodex_OnCsPlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("userid"));
    if (!Nodex_IsPlayer(victim))
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker"));
    Nodex_SetOwned(payload, "victim", Nodex_PlayerActor(victim, true));

    // Only Global Offensive has assists and penetration. What an event doesn't have reads as 0.
    int assister = event.GetInt("assister") > 0 ? GetClientOfUserId(event.GetInt("assister")) : 0;
    if (Nodex_IsPlayer(assister))
    {
        JSONArray assisters = new JSONArray();
        Nodex_PushActor(assisters, Nodex_PlayerActor(assister, true));
        Nodex_SetOwned(payload, "assisters", assisters);
    }

    Nodex_SetWeapon(payload, event);

    JSONObject attributes = new JSONObject();
    if (event.GetBool("headshot"))
    {
        attributes.SetBool("headshot", true);
    }
    if (event.GetInt("penetrated") > 0)
    {
        attributes.SetInt("penetrated", event.GetInt("penetrated"));
    }
    if (attributes.Size > 0)
    {
        payload.Set("attributes", attributes);
    }
    delete attributes;

    Nodex_SendEvent("kill", payload);
}

// ---------------------------------------------------------------------------------------------------------------------
// Rounds
public void Nodex_OnCsRoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_sCsSite[0]    = '\0';
    g_iCsDecidedMap = -1;

    if (Nodex_CsIsWarmup())
    {
        // A warmup can also begin in the middle of a round.
        Nodex_FinishRound();
        Nodex_EndRound(0, "restarted");
        return;
    }

    Nodex_StartRound();
}

public void Nodex_OnCsRoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    g_iCsDecidedMap = g_iWorldGeneration;

    // The number in the event differs between the games. The message is the same but for a prefix: "#Target_Bombed" and
    // "#SFUI_Notice_Target_Bombed".
    char reason[64];
    event.GetString("message", reason, sizeof(reason));
    ReplaceStringEx(reason, sizeof(reason), "#", "");
    ReplaceStringEx(reason, sizeof(reason), "SFUI_Notice_", "", _, _, false);
    for (int i = 0; reason[i] != '\0'; i++)
    {
        reason[i] = CharToLower(reason[i]);
    }

    // Nobody wins a draw.
    int winner = event.GetInt("winner");
    Nodex_DecideRound(winner >= CS_TERRORISTS ? winner : 0, reason);
}

// ---------------------------------------------------------------------------------------------------------------------
// The bomb
public void Nodex_OnCsBombPlanted(Event event, const char[] name, bool dontBroadcast)
{
    JSONObject payload = new JSONObject();
    if (!Nodex_SetPlayer(payload, "player", event.GetInt("userid")))
    {
        delete payload;
        return;
    }

    // The site in the event is an entity, which has no letter. Whoever planted the bomb stands on it.
    float position[3];
    GetClientAbsOrigin(GetClientOfUserId(event.GetInt("userid")), position);
    Nodex_CsSiteAt(position, g_sCsSite, sizeof(g_sCsSite));

    Nodex_CsSendBomb("bomb_planted", payload);
}

public void Nodex_OnCsBombDefused(Event event, const char[] name, bool dontBroadcast)
{
    int        userId  = event.GetInt("userid");
    JSONObject payload = new JSONObject();
    if (!Nodex_SetPlayer(payload, "player", userId))
    {
        delete payload;
        return;
    }

    JSONObject attributes = new JSONObject();
    attributes.SetBool("kit", GetEntProp(GetClientOfUserId(userId), Prop_Send, "m_bHasDefuser") != 0);
    Nodex_SetOwned(payload, "attributes", attributes);

    Nodex_CsSendBomb("bomb_defused", payload);
}

public void Nodex_OnCsBombExploded(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_CsSendBomb("bomb_exploded", new JSONObject());
}

void Nodex_CsSendBomb(const char[] name, JSONObject payload)
{
    // Not known when the plugin was loaded after the bomb was planted.
    int bomb = FindEntityByClassname(-1, "planted_c4");
    if (g_sCsSite[0] == '\0' && bomb != -1)
    {
        float position[3];
        GetEntPropVector(bomb, Prop_Data, "m_vecAbsOrigin", position);
        Nodex_CsSiteAt(position, g_sCsSite, sizeof(g_sCsSite));
    }

    if (g_sCsSite[0] != '\0')
    {
        payload.SetString("site", g_sCsSite);
    }

    char type[64];
    Nodex_GameType(name, type, sizeof(type));
    Nodex_SendEvent(type, payload);
}

/**
 * Writes the letter of the bomb site nearest to position, or nothing on a map without sites.
 */
void Nodex_CsSiteAt(const float position[3], char[] site, int maxlen)
{
    site[0]      = '\0';

    int resource = GetPlayerResourceEntity();
    if (resource == -1)
    {
        return;
    }

    float centerA[3], centerB[3];
    GetEntPropVector(resource, Prop_Send, "m_bombsiteCenterA", centerA);
    GetEntPropVector(resource, Prop_Send, "m_bombsiteCenterB", centerB);

    // A site the map doesn't have is at the origin.
    bool hasA = GetVectorLength(centerA, true) > 0.0;
    bool hasB = GetVectorLength(centerB, true) > 0.0;
    if (hasA && (!hasB || GetVectorDistance(position, centerA, true) <= GetVectorDistance(position, centerB, true)))
    {
        strcopy(site, maxlen, "A");
    }
    else if (hasB)
    {
        strcopy(site, maxlen, "B");
    }
}

/**
 * Returns the bomb that is ticking, or -1.
 */
int Nodex_CsTickingBomb()
{
    int bomb = -1;
    while ((bomb = FindEntityByClassname(bomb, "planted_c4")) != -1)
    {
        if (GetEntProp(bomb, Prop_Send, "m_bBombTicking"))
        {
            return bomb;
        }
    }

    return -1;
}

// ---------------------------------------------------------------------------------------------------------------------
// The live world
void Nodex_CsWorld()
{
    Nodex_AddWorldTeam(CS_TERRORISTS, "Terrorists", "#d6a54a", GetTeamScore(CS_TERRORISTS));
    Nodex_AddWorldTeam(CS_COUNTER_TERRORISTS, "Counter-Terrorists", "#5b8fd6", GetTeamScore(CS_COUNTER_TERRORISTS));

    char  state[16];
    any   endsAt = NODEX_UNSET;
    int   bomb   = Nodex_CsTickingBomb();
    // When the players can move, which is when the round's own time begins.
    float start  = GameRules_GetPropFloat("m_fRoundStartTime");

    if (Nodex_CsIsWarmup())
    {
        state = "waiting";
    }
    else if (g_iCsDecidedMap == g_iWorldGeneration)
    {
        state = "ended";
    }
    else if (bomb != -1)
    {
        state  = "bomb_planted";
        endsAt = Nodex_EndsAt(GetEntPropFloat(bomb, Prop_Send, "m_flC4Blow"));
    }
    else if (GameRules_GetProp("m_bFreezePeriod"))
    {
        state  = "setup";
        endsAt = Nodex_EndsAt(start);
    }
    else
    {
        state  = "running";
        endsAt = Nodex_EndsAt(start + float(GameRules_GetProp("m_iRoundTime")));
    }

    any attributes[1];
    Nodex_SetWorldRound(state, endsAt, attributes, 0);
}

bool Nodex_CsPlayer(int client, any[] record)
{
    record[NodexEntity_MaxHealth] = GetEntProp(client, Prop_Data, "m_iMaxHealth");

    int weapon                    = IsPlayerAlive(client) ? GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") : -1;
    if (weapon != -1)
    {
        char name[64];
        Nodex_WeaponName(weapon, name, sizeof(name));
        record[g_iCsWeapon] = Nodex_Text(name);
    }

    return true;
}

bool Nodex_CsBomb(int entity, any[] record)
{
    // It stays for a while after it was defused or went off.
    if (!GetEntProp(entity, Prop_Send, "m_bBombTicking"))
    {
        return false;
    }

    record[NodexEntity_Team]          = CS_TERRORISTS;
    record[NodexEntity_ObjectiveType] = Nodex_Text("bomb");

    char  site[2];
    float position[3];
    GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", position);
    Nodex_CsSiteAt(position, site, sizeof(site));
    if (site[0] != '\0')
    {
        record[NodexEntity_Site] = Nodex_Text(site);
    }

    return true;
}

bool Nodex_CsHostage(int entity, any[] record)
{
    // A rescued hostage stays where they were brought, unseen.
    if (!g_bCsGo && GetEntProp(entity, Prop_Send, "m_isRescued"))
    {
        return false;
    }

    Nodex_SetHealth(entity, record);
    Nodex_SetYaw(entity, record);
    return true;
}
