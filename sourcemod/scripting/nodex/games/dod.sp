// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Day of Defeat: Source.
 */

#if defined _nodex_dod_included
    #endinput
#endif
#define _nodex_dod_included

#define DOD_TEAM_ALLIES        2
#define DOD_TEAM_AXIS          3

// The states of the game rules that matter here (m_iRoundState).
#define DOD_STATE_STARTGAME    2
#define DOD_STATE_PREROUND     3
#define DOD_STATE_RUNNING      4

// The most control points a map can have.
#define DOD_MAX_CONTROL_POINTS 8

// By m_iPlayerClass.
char g_sDodClasses[][] = {
    "rifleman",
    "assault",
    "support",
    "sniper",
    "machinegunner",
    "rocket"
};

char g_sDodGrenades[][] = {
    "frag_us",
    "frag_ger",
    "smoke_us",
    "smoke_ger",
    "riflegren_us",
    "riflegren_ger"
};

char g_sDodProjectiles[][] = {
    "grenade_frag_us",
    "grenade_frag_ger",
    "grenade_smoke_us",
    "grenade_smoke_ger",
    "grenade_riflegren_us",
    "grenade_riflegren_ger",
    "rocket_bazooka",
    "rocket_pschreck"
};

// By final_event of dod_win_panel.
char g_sDodWinReasons[][] = {
    "",
    "bomb_exploded",
    "all_flags_captured",
    "time_limit"
};

int g_iDodClass;
// The map on which a warmup is being played.
int g_iDodWarmupMap = -1;
int g_iDodObjectiveResource = INVALID_ENT_REFERENCE;

/**
 * Sets up everything only Day of Defeat: Source has.
 */
void Nodex_DodStart()
{
    g_Game.spawned = Nodex_DodSpawned;
    g_Game.items   = Nodex_DodItems;
    g_Game.world   = Nodex_DodWorld;
    g_Game.score   = Nodex_DodScore;
    g_Game.player  = Nodex_DodPlayer;

    Nodex_RoundsStart();
    Nodex_HookGameEvent("dod_round_start", Nodex_OnDodRoundReset);
    Nodex_HookGameEvent("dod_round_active", Nodex_OnDodRoundActive);
    Nodex_HookGameEvent("dod_round_win", Nodex_OnDodRoundWin);
    Nodex_HookGameEvent("dod_win_panel", Nodex_OnDodWinPanel);
    Nodex_HookGameEvent("dod_warmup_begins", Nodex_OnDodWarmupBegins);
    Nodex_HookGameEvent("dod_warmup_ends", Nodex_OnDodWarmupEnds);

    Nodex_HookGameEvent("player_death", Nodex_OnDodPlayerDeath, "kill");
    Nodex_HookGameEvent("dod_point_captured", Nodex_OnDodPointCaptured, "objective_captured");

    g_iDodClass = Nodex_AddEntityAttribute("class", NodexField_Text);

    Nodex_TrackClass("dod_control_point", NodexKind_Objective, Nodex_DodControlPoint);
    for (int i = 0; i < sizeof(g_sDodProjectiles); i++)
    {
        Nodex_TrackClass(g_sDodProjectiles[i], NodexKind_Projectile, Nodex_CollectPlain);
    }
}

/**
 * Returns the rounds team won. What the game calls a team's score are the points for holding flags.
 */
int Nodex_DodScore(int team)
{
    int entity = GetTeamEntity(team);
    return entity == -1 ? 0 : GetEntProp(entity, Prop_Send, "m_iRoundsWon");
}

// ---------------------------------------------------------------------------------------------------------------------
// Players
/**
 * Returns the class of client by the game's name, or nothing when they have none.
 */
void Nodex_DodClass(int client, char[] name, int maxlen)
{
    int class = GetEntProp(client, Prop_Send, "m_iPlayerClass");
    name[0]   = '\0';
    if (class >= 0 && class < sizeof(g_sDodClasses))
    {
        strcopy(name, maxlen, g_sDodClasses[class]);
    }
}

bool Nodex_DodSpawned(int client, JSONObject attributes)
{
    char class[32];
    Nodex_DodClass(client, class, sizeof(class));

    // The game also spawns players who have yet to choose a team and class.
    if (GetClientTeam(client) < DOD_TEAM_ALLIES || class[0] == '\0')
    {
        return false;
    }

    attributes.SetString("class", class);
    return true;
}

bool Nodex_DodItems(int client, JSONArray items)
{
    Nodex_AddWeapons(client, items, g_sDodGrenades, sizeof(g_sDodGrenades));
    return true;
}

public void Nodex_OnDodPlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("userid"));
    if (!Nodex_IsPlayer(victim))
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker"));
    Nodex_SetOwned(payload, "victim", Nodex_PlayerActor(victim, true));
    Nodex_SetWeapon(payload, event);
    Nodex_SendEvent("kill", payload);
}

// ---------------------------------------------------------------------------------------------------------------------
// Rounds
public void Nodex_OnDodRoundReset(Event event, const char[] name, bool dontBroadcast)
{
    // Everyone respawned without a winner, such as after mp_restartgame.
    Nodex_FinishRound();
    Nodex_EndRound(0, "restarted");
}

public void Nodex_OnDodRoundActive(Event event, const char[] name, bool dontBroadcast)
{
    if (g_iDodWarmupMap != g_iWorldGeneration)
    {
        Nodex_StartRound();
    }
}

public void Nodex_OnDodRoundWin(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_DecideRound(event.GetInt("team"), "");
}

public void Nodex_OnDodWinPanel(Event event, const char[] name, bool dontBroadcast)
{
    // The only event that says how a round was won.
    int number = event.GetInt("final_event");
    if (number > 0 && number < sizeof(g_sDodWinReasons))
    {
        Nodex_DecideRound(0, g_sDodWinReasons[number]);
    }
}

public void Nodex_OnDodWarmupBegins(Event event, const char[] name, bool dontBroadcast)
{
    g_iDodWarmupMap = g_iWorldGeneration;
}

public void Nodex_OnDodWarmupEnds(Event event, const char[] name, bool dontBroadcast)
{
    g_iDodWarmupMap = -1;
}

// ---------------------------------------------------------------------------------------------------------------------
// Flags
/**
 * The entity that holds the state of the flags, or -1.
 */
int Nodex_DodObjectiveResource()
{
    int entity = EntRefToEntIndex(g_iDodObjectiveResource);
    if (entity == INVALID_ENT_REFERENCE)
    {
        entity                  = FindEntityByClassname(-1, "dod_objective_resource");
        g_iDodObjectiveResource = entity == -1 ? INVALID_ENT_REFERENCE : EntIndexToEntRef(entity);
    }

    return entity;
}

/**
 * Returns the number by which the game and its events know the flag point, or -1.
 *
 * The flag itself has it in a field SourceMod can't read. The game copies the position of each flag to the number's place
 * in the objective resource, so the position tells which one it is.
 */
int Nodex_DodPointIndex(int resource, int point)
{
    float position[3], candidate[3];
    GetEntPropVector(point, Prop_Data, "m_vecAbsOrigin", position);

    int count = GetEntProp(resource, Prop_Send, "m_iNumControlPoints");
    for (int i = 0; i < count && i < DOD_MAX_CONTROL_POINTS; i++)
    {
        GetEntPropVector(resource, Prop_Send, "m_vCPPositions", candidate, i);
        if (GetVectorDistance(position, candidate) < 1.0)
        {
            return i;
        }
    }

    return -1;
}

public void Nodex_OnDodPointCaptured(Event event, const char[] name, bool dontBroadcast)
{
    int resource = Nodex_DodObjectiveResource();
    int index    = event.GetInt("cp");
    int point    = -1;
    while (resource != -1 && (point = FindEntityByClassname(point, "dod_control_point")) != -1)
    {
        if (Nodex_DodPointIndex(resource, point) == index)
        {
            break;
        }
    }

    // The event has no team, but whoever captured the flag does.
    char cappers[MAXPLAYERS + 1];
    event.GetString("cappers", cappers, sizeof(cappers));
    if (point == -1 || !Nodex_IsPlayer(cappers[0]))
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_SetId(payload, "objective", Nodex_EntityKey(point));

    char pointName[128];
    event.GetString("cpname", pointName, sizeof(pointName));
    if (pointName[0] != '\0')
    {
        payload.SetString("name", pointName);
    }

    Nodex_SetId(payload, "team", GetClientTeam(cappers[0]));
    Nodex_SetOwned(payload, "players", Nodex_Cappers(event));
    Nodex_SendEvent("objective_captured", payload);
}

// ---------------------------------------------------------------------------------------------------------------------
// The live world
void Nodex_DodWorld()
{
    Nodex_AddWorldTeam(DOD_TEAM_ALLIES, "Allies", "#4c7a4c", Nodex_DodScore(DOD_TEAM_ALLIES));
    Nodex_AddWorldTeam(DOD_TEAM_AXIS, "Axis", "#a83c3c", Nodex_DodScore(DOD_TEAM_AXIS));

    int  number = GameRules_GetProp("m_iRoundState");
    char state[16];
    if (number <= DOD_STATE_STARTGAME || g_iDodWarmupMap == g_iWorldGeneration)
    {
        state = "waiting";
    }
    else if (number == DOD_STATE_PREROUND)
    {
        state = "setup";
    }
    else
    {
        state = number == DOD_STATE_RUNNING ? "running" : "ended";
    }

    any attributes[1];
    Nodex_SetWorldRound(state, NODEX_UNSET, attributes, 0);
}

bool Nodex_DodPlayer(int client, any[] record)
{
    record[NodexEntity_MaxHealth] = GetEntProp(client, Prop_Data, "m_iMaxHealth");

    char class[32];
    Nodex_DodClass(client, class, sizeof(class));
    if (class[0] != '\0')
    {
        record[g_iDodClass] = Nodex_Text(class);
    }

    return true;
}

bool Nodex_DodControlPoint(int entity, any[] record)
{
    int resource = Nodex_DodObjectiveResource();
    int index    = resource == -1 ? -1 : Nodex_DodPointIndex(resource, entity);
    if (index == -1 || !GetEntProp(resource, Prop_Send, "m_bCPIsVisible", _, index))
    {
        return false;
    }

    char name[128];
    GetEntPropString(entity, Prop_Data, "m_iszPrintName", name, sizeof(name));
    if (name[0] != '\0')
    {
        record[NodexEntity_Name] = Nodex_Text(name);
    }

    int owner                         = GetEntProp(resource, Prop_Send, "m_iOwner", _, index);
    record[NodexEntity_Team]          = owner >= DOD_TEAM_ALLIES ? owner : NODEX_UNSET;
    record[NodexEntity_ObjectiveType] = Nodex_Text("control_point");

    int capturing                     = GetEntProp(resource, Prop_Send, "m_iCappingTeam", _, index);
    if (capturing >= DOD_TEAM_ALLIES)
    {
        record[NodexEntity_Capturing] = capturing;
    }

    return true;
}
