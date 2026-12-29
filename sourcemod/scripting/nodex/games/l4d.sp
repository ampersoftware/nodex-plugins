// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Left 4 Dead and Left 4 Dead 2, which differ in little.
 */

#if defined _nodex_l4d_included
    #endinput
#endif
#define _nodex_l4d_included

#define L4D_TEAM_SURVIVORS 2
#define L4D_TEAM_INFECTED  3

// By m_zombieClass. Left 4 Dead 2 put its own in the middle.
char g_sL4dInfected[][]  = { "", "smoker", "boomer", "hunter", "witch", "tank" };
char g_sL4d2Infected[][] = { "", "smoker", "boomer", "hunter", "spitter", "jockey", "charger", "witch", "tank" };

// The models of the survivors and who they are. The number the game has for them means another one on some maps.
char g_sL4dModels[][]    = { "gambler", "producer", "coach", "mechanic", "namvet", "teenangst", "biker", "manager" };
char g_sL4dSurvivors[][] = { "nick", "rochelle", "coach", "ellis", "bill", "zoey", "francis", "louis" };

char g_sL4dSlots[][] = {
    "primary",
    "secondary",
    "throwable",
    "medical",
    "pills"
};

char g_sL4dProjectiles[][] = {
    "pipe_bomb_projectile",
    "molotov_projectile",
    "vomitjar_projectile",
    "grenade_launcher_projectile",
    "spitter_projectile",
    "tank_rock"
};

bool g_bL4d2;
// Whether a round is about to start in the next frame.
bool g_bL4dStarting;

int  g_iL4dSurvivor;
int  g_iL4dInfectedClass;
int  g_iL4dIncapacitated;
int  g_iL4dGhost;

/**
 * Sets up everything only the Left 4 Dead games have.
 */
void Nodex_L4dStart()
{
    g_bL4d2        = StrEqual(g_Game.id, "left4dead2");
    g_Game.mode    = Nodex_L4dMode;
    g_Game.spawned = Nodex_L4dSpawned;
    g_Game.items   = Nodex_L4dItems;
    g_Game.world   = Nodex_L4dWorld;
    g_Game.player  = Nodex_L4dPlayer;

    Nodex_RoundsStart();
    Nodex_HookGameEvent("round_start", Nodex_OnL4dRoundStart);
    Nodex_HookGameEvent("mission_lost", Nodex_OnL4dMissionLost);
    Nodex_HookGameEvent("map_transition", Nodex_OnL4dSafeRoom);
    Nodex_HookGameEvent("finale_win", Nodex_OnL4dFinaleWin);
    Nodex_HookGameEvent("round_end", Nodex_OnL4dRoundEnd);

    Nodex_HookGameEvent("player_death", Nodex_OnL4dPlayerDeath, "kill");

    char type[64];
    Nodex_GameType("player_incapacitated", type, sizeof(type));
    Nodex_HookGameEvent("player_incapacitated", Nodex_OnL4dIncapacitated, type);
    Nodex_GameType("player_revived", type, sizeof(type));
    Nodex_HookGameEvent("revive_success", Nodex_OnL4dRevived, type);
    if (g_bL4d2)
    {
        Nodex_HookGameEvent("defibrillator_used", Nodex_OnL4dDefibrillated, "left4dead2:survivor_defibrillated");
    }

    g_iL4dSurvivor      = Nodex_AddEntityAttribute("survivor", NodexField_Text);
    g_iL4dInfectedClass = Nodex_AddEntityAttribute("infected", NodexField_Text);
    g_iL4dIncapacitated = Nodex_AddEntityAttribute("incapacitated", NodexField_Bool);
    g_iL4dGhost         = Nodex_AddEntityAttribute("ghost", NodexField_Bool);

    for (int i = 0; i < sizeof(g_sL4dProjectiles); i++)
    {
        Nodex_TrackClass(g_sL4dProjectiles[i], NodexKind_Projectile, Nodex_CollectPlain);
    }
    Nodex_TrackClass("witch", NodexKind_Npc, Nodex_L4dWitch);
    Nodex_TrackClass("infected", NodexKind_Npc, Nodex_L4dCommon);
}

void Nodex_L4dMode(char[] mode, int maxlen)
{
    ConVar cvar = FindConVar("mp_gamemode");
    if (cvar != null)
    {
        cvar.GetString(mode, maxlen);
    }
}

// ---------------------------------------------------------------------------------------------------------------------
// Players
/**
 * Writes which special infected client is, or nothing.
 */
void Nodex_L4dInfectedName(int client, char[] name, int maxlen)
{
    int class = GetEntProp(client, Prop_Send, "m_zombieClass");
    name[0]   = '\0';
    if (g_bL4d2 && class > 0 && class < sizeof(g_sL4d2Infected))
    {
        strcopy(name, maxlen, g_sL4d2Infected[class]);
    }
    else if (!g_bL4d2 && class > 0 && class < sizeof(g_sL4dInfected))
    {
        strcopy(name, maxlen, g_sL4dInfected[class]);
    }
}

/**
 * Writes which survivor client is, or nothing.
 */
void Nodex_L4dSurvivorName(int client, char[] name, int maxlen)
{
    char model[PLATFORM_MAX_PATH];
    GetClientModel(client, model, sizeof(model));

    name[0] = '\0';
    for (int i = 0; i < sizeof(g_sL4dModels); i++)
    {
        if (StrContains(model, g_sL4dModels[i], false) != -1)
        {
            strcopy(name, maxlen, g_sL4dSurvivors[i]);
            return;
        }
    }
}

/**
 * Whether client is one of the infected choosing where to spawn. Nobody can see or hurt them.
 */
bool Nodex_L4dIsGhost(int client)
{
    return GetClientTeam(client) == L4D_TEAM_INFECTED && GetEntProp(client, Prop_Send, "m_isGhost") != 0;
}

bool Nodex_L4dSpawned(int client, JSONObject attributes)
{
    int team = GetClientTeam(client);
    if (team < L4D_TEAM_SURVIVORS || Nodex_L4dIsGhost(client))
    {
        return false;
    }

    char name[32];
    if (team == L4D_TEAM_INFECTED)
    {
        Nodex_L4dInfectedName(client, name, sizeof(name));
    }
    else
    {
        Nodex_L4dSurvivorName(client, name, sizeof(name));
    }

    if (name[0] != '\0')
    {
        attributes.SetString(team == L4D_TEAM_INFECTED ? "infected" : "survivor", name);
    }
    return true;
}

bool Nodex_L4dItems(int client, JSONArray items)
{
    if (GetClientTeam(client) != L4D_TEAM_SURVIVORS)
    {
        return false;
    }

    for (int slot = 0; slot < sizeof(g_sL4dSlots); slot++)
    {
        int weapon = GetPlayerWeaponSlot(client, slot);
        if (weapon == -1)
        {
            continue;
        }

        char classname[64];
        GetEntityClassname(weapon, classname, sizeof(classname));

        JSONObject item = new JSONObject();
        item.SetString("slot", g_sL4dSlots[slot]);
        item.SetString("class", classname);

        JSONObject attributes = new JSONObject();
        // Pistols never run out.
        if (slot == 0)
        {
            Nodex_SetAmmunition(attributes, client, weapon);
        }
        Nodex_L4dSetMelee(attributes, weapon);
        if (attributes.Size > 0)
        {
            item.Set("attributes", attributes);
        }
        delete attributes;

        items.Push(item);
        delete item;
    }

    return true;
}

/**
 * Adds which melee weapon weapon is. They all share a class.
 */
void Nodex_L4dSetMelee(JSONObject attributes, int weapon)
{
    char classname[64];
    GetEntityClassname(weapon, classname, sizeof(classname));
    if (!StrEqual(classname, "weapon_melee"))
    {
        return;
    }

    char melee[64];
    GetEntPropString(weapon, Prop_Data, "m_strMapSetScriptName", melee, sizeof(melee));
    if (melee[0] != '\0')
    {
        attributes.SetString("melee", melee);
    }
}

/**
 * Adds the player or creature that attacked, if there is one. Anything else, such as fire, is no attacker.
 */
void Nodex_L4dSetAttacker(JSONObject payload, Event event)
{
    int entity = event.GetInt("attackerentid");
    if (!Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker")) && Nodex_L4dIsCreature(entity))
    {
        Nodex_SetOwned(payload, "attacker", Nodex_L4dCreatureActor(entity));
    }
}

bool Nodex_L4dIsCreature(int entity)
{
    if (entity <= MaxClients || !IsValidEntity(entity))
    {
        return false;
    }

    char classname[64];
    GetEntityClassname(entity, classname, sizeof(classname));
    return StrEqual(classname, "witch") || StrEqual(classname, "infected");
}

/**
 * Describes a Witch or common infected. The game gives them no team that means anything.
 */
JSONObject Nodex_L4dCreatureActor(int entity)
{
    JSONObject actor = Nodex_EntityActor(entity);
    actor.Remove("team");
    return actor;
}

public void Nodex_OnL4dPlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int victim   = event.GetInt("userid") > 0 ? GetClientOfUserId(event.GetInt("userid")) : 0;
    int attacker = event.GetInt("attacker") > 0 ? GetClientOfUserId(event.GetInt("attacker")) : 0;
    int entity   = event.GetInt("entityid");

    JSONObject actor;
    if (Nodex_IsPlayer(victim))
    {
        actor = Nodex_PlayerActor(victim, true);
    }
    else if (Nodex_IsPlayer(attacker) && Nodex_L4dIsCreature(entity))
    {
        // The game sends the event for every common infected too, which are far too many to report.
        char classname[64];
        GetEntityClassname(entity, classname, sizeof(classname));
        if (!StrEqual(classname, "witch"))
        {
            return;
        }
        actor = Nodex_L4dCreatureActor(entity);
    }
    else
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_L4dSetAttacker(payload, event);
    Nodex_SetOwned(payload, "victim", actor);
    Nodex_SetWeapon(payload, event);

    JSONObject attributes = new JSONObject();
    if (event.GetBool("headshot"))
    {
        attributes.SetBool("headshot", true);
    }

    // The game reports every melee weapon as "melee".
    char weapon[64];
    event.GetString("weapon", weapon, sizeof(weapon));
    int held = StrEqual(weapon, "melee") && Nodex_IsPlayer(attacker) ? GetPlayerWeaponSlot(attacker, 1) : -1;
    if (held != -1)
    {
        Nodex_L4dSetMelee(attributes, held);
    }

    if (attributes.Size > 0)
    {
        payload.Set("attributes", attributes);
    }
    delete attributes;

    Nodex_SendEvent("kill", payload);
}

public void Nodex_OnL4dIncapacitated(Event event, const char[] name, bool dontBroadcast)
{
    // A dying Tank sends the event too.
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (!Nodex_IsPlayer(client) || GetClientTeam(client) == L4D_TEAM_INFECTED)
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, true));
    Nodex_L4dSetAttacker(payload, event);
    Nodex_SetWeapon(payload, event);

    char type[64];
    Nodex_GameType("player_incapacitated", type, sizeof(type));
    Nodex_SendEvent(type, payload);
}

public void Nodex_OnL4dRevived(Event event, const char[] name, bool dontBroadcast)
{
    char type[64];
    Nodex_GameType("player_revived", type, sizeof(type));
    Nodex_L4dSendHelped(type, event);
}

public void Nodex_OnL4dDefibrillated(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_L4dSendHelped("left4dead2:survivor_defibrillated", event);
}

/**
 * Reports that a survivor (the event's subject) was helped by another.
 */
void Nodex_L4dSendHelped(const char[] type, Event event)
{
    JSONObject payload = new JSONObject();
    if (!Nodex_SetPlayer(payload, "player", event.GetInt("subject")))
    {
        delete payload;
        return;
    }

    Nodex_SetPlayer(payload, "by", event.GetInt("userid"));
    Nodex_SendEvent(type, payload);
}

// ---------------------------------------------------------------------------------------------------------------------
// Rounds
public void Nodex_OnL4dRoundStart(Event event, const char[] name, bool dontBroadcast)
{
    // On a new map the event can come before OnMapStart, which starts the count over.
    if (!g_bL4dStarting)
    {
        g_bL4dStarting = true;
        RequestFrame(Nodex_OnL4dRoundReady);
    }
}

public void Nodex_OnL4dRoundReady(any data)
{
    if (g_sMap[0] == '\0')
    {
        RequestFrame(Nodex_OnL4dRoundReady);
        return;
    }

    g_bL4dStarting = false;
    Nodex_StartRound();
}

public void Nodex_OnL4dMissionLost(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_DecideRound(L4D_TEAM_INFECTED, "survivors_dead");
}

public void Nodex_OnL4dSafeRoom(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_DecideRound(L4D_TEAM_SURVIVORS, "safe_room_reached");
}

public void Nodex_OnL4dFinaleWin(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_DecideRound(L4D_TEAM_SURVIVORS, "finale_won");
}

public void Nodex_OnL4dRoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    // It comes with the events above, except in versus, survival and scavenge. There it can come twice, and the winner in
    // it is not that of the round, so none is given.
    Nodex_DecideRound(0, "");
}

// ---------------------------------------------------------------------------------------------------------------------
// The live world
void Nodex_L4dWorld()
{
    Nodex_AddWorldTeam(L4D_TEAM_SURVIVORS, "Survivors", "#6f9fc8", NODEX_UNSET);
    Nodex_AddWorldTeam(L4D_TEAM_INFECTED, "Infected", "#b04a3a", NODEX_UNSET);

    // The game's rules don't say, so the rounds do. A round whose start was missed is being played.
    char state[16];
    if (g_bRoundOpen || !g_bRoundsKnown)
    {
        state = "running";
    }
    else
    {
        state = g_iRound > 0 ? "ended" : "waiting";
    }

    any attributes[1];
    Nodex_SetWorldRound(state, NODEX_UNSET, attributes, 0);
}

bool Nodex_L4dPlayer(int client, any[] record)
{
    record[NodexEntity_MaxHealth] = GetEntProp(client, Prop_Data, "m_iMaxHealth");

    char name[32];
    int  team = GetClientTeam(client);
    if (team == L4D_TEAM_INFECTED)
    {
        Nodex_L4dInfectedName(client, name, sizeof(name));
        if (name[0] != '\0')
        {
            record[g_iL4dInfectedClass] = Nodex_Text(name);
        }
        if (Nodex_L4dIsGhost(client))
        {
            record[g_iL4dGhost] = true;
        }
    }
    else if (team == L4D_TEAM_SURVIVORS)
    {
        Nodex_L4dSurvivorName(client, name, sizeof(name));
        if (name[0] != '\0')
        {
            record[g_iL4dSurvivor] = Nodex_Text(name);
        }
        if (IsPlayerAlive(client) && GetEntProp(client, Prop_Send, "m_isIncapacitated"))
        {
            record[g_iL4dIncapacitated] = true;
        }
    }

    return true;
}

bool Nodex_L4dWitch(int entity, any[] record)
{
    record[NodexEntity_Team] = NODEX_UNSET;
    Nodex_SetHealth(entity, record);
    Nodex_SetYaw(entity, record);
    return true;
}

bool Nodex_L4dCommon(int entity, any[] record)
{
    // There can be dozens, so only what is needed to draw them is sent.
    record[NodexEntity_Team]  = NODEX_UNSET;
    record[NodexEntity_Alive] = true;
    return GetEntProp(entity, Prop_Data, "m_iHealth") > 0;
}
