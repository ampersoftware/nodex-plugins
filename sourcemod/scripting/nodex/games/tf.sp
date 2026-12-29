// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Team Fortress 2.
 *
 * Only properties and events are used, not the TF2 extension, because the same plugin runs in every game. Their names
 * and meaning were checked against Valve's published source (github.com/ValveSoftware/source-sdk-2013).
 */

#if defined _nodex_tf_included
    #endinput
#endif
#define _nodex_tf_included

#define TF_TEAM_RED             2
#define TF_TEAM_BLU             3

// player_death: the victim only feigned death, with the Dead Ringer.
#define TF_DEATH_FEIGNED        (1 << 5)

// teamplay_flag_event: someone brought the flag, or the bomb, to its goal.
#define TF_FLAG_CAPTURED        2

// m_nFlagStatus
#define TF_FLAG_CARRIED         1
#define TF_FLAG_DROPPED         2

// The states of the game rules that matter here (m_iRoundState).
#define TF_STATE_STARTGAME      2
#define TF_STATE_PREROUND       3
#define TF_STATE_RUNNING        4
#define TF_STATE_SUDDEN_DEATH   7
#define TF_STATE_BETWEEN_ROUNDS 10

// The building types of events. The next one is the sapper, which is no building of its own.
#define TF_BUILDINGS            3

// The most control points a map can have.
#define TF_MAX_CONTROL_POINTS   8

char g_sTfBuildings[][] = {
    "obj_dispenser",
    "obj_teleporter",
    "obj_sentrygun"
};

char g_sTfClasses[][] = {
    "",
    "scout",
    "sniper",
    "soldier",
    "demoman",
    "medic",
    "heavy",
    "pyro",
    "spy",
    "engineer"
};

char g_sTfSlots[][] = {
    "primary",
    "secondary",
    "melee",
    "pda",
    "pda2"
};

// By winreason of teamplay_round_win.
char g_sTfWinReasons[][] = {
    "",
    "all_points_captured",
    "opponents_dead",
    "flag_capture_limit",
    "defend_until_time_limit",
    "stalemate",
    "time_limit",
    "win_limit",
    "win_diff_limit",
    "rd_reactor_captured",
    "rd_cores_collected",
    "rd_reactor_returned",
    "pd_points",
    "scored",
    "stopwatch_watching_rounds",
    "stopwatch_watching_final_round",
    "stopwatch_playing_rounds"
};

// By customkill of player_death: the names of TF_CUSTOM_ in tf2_stocks.inc.
char g_sTfCustomKills[][] = {
    "",
    "headshot",
    "backstab",
    "burning",
    "wrench_fix",
    "minigun",
    "suicide",
    "taunt_hadouken",
    "burning_flare",
    "taunt_high_noon",
    "taunt_grand_slam",
    "penetrate_my_team",
    "penetrate_all_players",
    "taunt_fencing",
    "penetrate_headshot",
    "taunt_arrow_stab",
    "telefrag",
    "burning_arrow",
    "flyingburn",
    "pumpkin_bomb",
    "decapitation",
    "taunt_grenade",
    "baseball",
    "charge_impact",
    "taunt_barbarian_swing",
    "air_sticky_burst",
    "defensive_sticky",
    "pickaxe",
    "rocket_directhit",
    "taunt_uberslice",
    "player_sentry",
    "standard_sticky",
    "shotgun_revenge_crit",
    "taunt_engineer_smash",
    "bleeding",
    "gold_wrench",
    "carried_building",
    "combo_punch",
    "taunt_engineer_arm",
    "fish_kill",
    "trigger_hurt",
    "decapitation_boss",
    "stickbomb_explosion",
    "aegis_round",
    "flare_explosion",
    "boots_stomp",
    "plasma",
    "plasma_charged",
    "plasma_gib",
    "practice_sticky",
    "eyeball_rocket",
    "headshot_decapitation",
    "taunt_armageddon",
    "flare_pellet",
    "cleaver",
    "cleaver_crit",
    "sapper_recorder_death",
    "merasmus_player_bomb",
    "merasmus_grenade",
    "merasmus_zap",
    "merasmus_decapitation",
    "cannonball_push",
    "taunt_allclass_guitar_riff",
    "throwable",
    "throwable_kill",
    "spell_teleport",
    "spell_skeleton",
    "spell_mirv",
    "spell_meteor",
    "spell_lightning",
    "spell_fireball",
    "spell_monoculus",
    "spell_blastjump",
    "spell_bats",
    "spell_tiny",
    "kart",
    "giant_hammer",
    "rune_reflect",
    "dragons_fury_ignite",
    "dragons_fury_bonus_burning",
    "slap_kill",
    "croc",
    "tauntatk_gasblast",
    "axtinguisher_boosted",
    "krampus_melee",
    "krampus_ranged",
    "tauntatk_trickshot"
};

// Cells of the attributes the live world has here.
int  g_iTfClass;
int  g_iTfGiant;
int  g_iTfLevel;

// References to entities there is one of, looked up again when they are gone.
int  g_iTfObjectiveResource = INVALID_ENT_REFERENCE;

// Whether the robots deployed the bomb in this wave.
bool g_bTfBombDeployed;
// The tank whose destruction was reported last.
int  g_iTfDestroyedTank = INVALID_ENT_REFERENCE;
// When the round's clock ran out as last read.
int  g_iTfEndsAt;

/**
 * Sets up everything only Team Fortress 2 has.
 */
void Nodex_TfStart()
{
    g_Game.mode    = Nodex_TfMode;
    g_Game.spawned = Nodex_TfSpawned;
    g_Game.items   = Nodex_TfItems;
    g_Game.world   = Nodex_TfWorld;
    g_Game.player  = Nodex_TfPlayer;

    Nodex_RoundsStart();
    Nodex_HookGameEvent("teamplay_round_start", Nodex_OnTfRoundReset);
    Nodex_HookGameEvent("teamplay_round_active", Nodex_OnTfRoundActive);
    Nodex_HookGameEvent("arena_round_start", Nodex_OnTfRoundActive);
    Nodex_HookGameEvent("teamplay_round_win", Nodex_OnTfRoundWin);

    Nodex_HookGameEvent("player_death", Nodex_OnTfPlayerDeath, "kill");
    Nodex_HookGameEvent("teamplay_point_captured", Nodex_OnTfPointCaptured, "objective_captured");
    Nodex_HookGameEvent("teamplay_flag_event", Nodex_OnTfFlagEvent, "objective_captured", "tf:mvm_bomb_deployed");
    Nodex_HookGameEvent("player_chargedeployed", Nodex_OnTfUberDeployed, "tf:uber_deployed");
    Nodex_HookGameEvent("player_builtobject", Nodex_OnTfBuildingBuilt, "tf:building_built");
    Nodex_HookGameEvent("object_destroyed", Nodex_OnTfBuildingDestroyed, "tf:building_destroyed");

    Nodex_HookGameEvent("mvm_begin_wave", Nodex_OnTfWaveBegin);
    Nodex_HookGameEvent("mvm_wave_complete", Nodex_OnTfWaveComplete);
    Nodex_HookGameEvent("mvm_wave_failed", Nodex_OnTfWaveFailed);
    Nodex_HookGameEvent("mvm_mission_complete", Nodex_OnTfMissionComplete, "tf:mvm_mission_completed");
    Nodex_HookGameEvent("npc_hurt", Nodex_OnTfNpcHurt, "kill");

    g_iTfClass = Nodex_AddEntityAttribute("class", NodexField_Text);
    g_iTfGiant = Nodex_AddEntityAttribute("giant", NodexField_Bool);
    g_iTfLevel = Nodex_AddEntityAttribute("level", NodexField_Int);

    // In the order Nodex_TfWorld gives them.
    Nodex_AddRoundAttribute("wave", NodexField_Int);
    Nodex_AddRoundAttribute("waves", NodexField_Int);

    Nodex_TrackClass("team_control_point", NodexKind_Objective, Nodex_TfControlPoint);
    Nodex_TrackClass("item_teamflag", NodexKind_Objective, Nodex_TfFlag);
    Nodex_TrackClass("team_train_watcher", NodexKind_Objective, Nodex_TfPayload);
    for (int i = 0; i < sizeof(g_sTfBuildings); i++)
    {
        Nodex_TrackClass(g_sTfBuildings[i], NodexKind_Building, Nodex_TfBuilding);
    }
    Nodex_TrackClass("tf_projectile_rocket", NodexKind_Projectile, Nodex_TfRocket);
    Nodex_TrackClass("tf_projectile_sentryrocket", NodexKind_Projectile, Nodex_TfRocket);
    Nodex_TrackClass("tf_projectile_energy_ball", NodexKind_Projectile, Nodex_TfRocket);
    Nodex_TrackClass("tf_projectile_pipe", NodexKind_Projectile, Nodex_TfPipe);
    Nodex_TrackClass("tf_projectile_pipe_remote", NodexKind_Projectile, Nodex_TfPipe);
    Nodex_TrackClass("tank_boss", NodexKind_Npc, Nodex_TfTank);
}

/**
 * Whether the map is played as Mann vs. Machine. Only the game's rules know: a map's name says nothing certain.
 */
bool Nodex_TfIsMvm()
{
    return GameRules_GetProp("m_bPlayingMannVsMachine") != 0;
}

void Nodex_TfMode(char[] mode, int maxlen)
{
    if (Nodex_TfIsMvm())
    {
        strcopy(mode, maxlen, "mvm");
    }
}

/**
 * Whether client is one of the robots of Mann vs. Machine. Hundreds of them come and go.
 */
bool Nodex_TfIsRobot(int client)
{
    return IsFakeClient(client) && Nodex_TfIsMvm() && GetClientTeam(client) != TF_TEAM_RED;
}

/**
 * The entity that holds the state of the control points and of Mann vs. Machine, or -1.
 */
int Nodex_TfObjectiveResource()
{
    int entity = EntRefToEntIndex(g_iTfObjectiveResource);
    if (entity == INVALID_ENT_REFERENCE)
    {
        entity                 = FindEntityByClassname(-1, "tf_objective_resource");
        g_iTfObjectiveResource = entity == -1 ? INVALID_ENT_REFERENCE : EntIndexToEntRef(entity);
    }

    return entity;
}

// ---------------------------------------------------------------------------------------------------------------------
// Players
bool Nodex_TfSpawned(int client, JSONObject attributes)
{
    // The game also spawns players who have yet to choose a team and class.
    int class = GetEntProp(client, Prop_Send, "m_iClass");
    if (GetClientTeam(client) < TF_TEAM_RED || class < 1 || class >= sizeof(g_sTfClasses) || Nodex_TfIsRobot(client))
    {
        return false;
    }

    attributes.SetString("class", g_sTfClasses[class]);
    return true;
}

void Nodex_TfItems(int client, JSONArray items)
{
    for (int slot = 0; slot < sizeof(g_sTfSlots); slot++)
    {
        int weapon = GetPlayerWeaponSlot(client, slot);
        if (weapon == -1)
        {
            continue;
        }

        char classname[64];
        GetEntityClassname(weapon, classname, sizeof(classname));

        JSONObject item = new JSONObject();
        item.SetString("slot", g_sTfSlots[slot]);
        item.SetString("class", classname);

        // Many items share a class. Only the game's item schema has their names, which SourceMod can't read.
        JSONObject attributes = new JSONObject();
        attributes.SetInt("item", GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex"));
        Nodex_SetOwned(item, "attributes", attributes);

        items.Push(item);
        delete item;
    }
}

public void Nodex_OnTfPlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("userid"));
    if (!Nodex_IsPlayer(victim) || event.GetInt("death_flags") & TF_DEATH_FEIGNED)
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker"));
    Nodex_SetOwned(payload, "victim", Nodex_PlayerActor(victim, true));

    int assister = event.GetInt("assister") > 0 ? GetClientOfUserId(event.GetInt("assister")) : 0;
    if (Nodex_IsPlayer(assister))
    {
        JSONArray assisters = new JSONArray();
        Nodex_PushActor(assisters, Nodex_PlayerActor(assister, true));
        Nodex_SetOwned(payload, "assisters", assisters);
    }

    Nodex_TfSetWeapon(payload, event);

    JSONObject attributes = new JSONObject();
    switch (event.GetInt("crit_type"))
    {
        case 1:
        {
            attributes.SetString("crit", "mini");
        }
        case 2:
        {
            attributes.SetString("crit", "full");
        }
    }

    int custom = event.GetInt("customkill");
    if (custom > 0 && custom < sizeof(g_sTfCustomKills))
    {
        attributes.SetString("custom", g_sTfCustomKills[custom]);
    }
    if (GetEntProp(victim, Prop_Send, "m_bIsMiniBoss"))
    {
        attributes.SetBool("victim_giant", true);
    }

    if (attributes.Size > 0)
    {
        payload.Set("attributes", attributes);
    }
    delete attributes;

    Nodex_SendEvent("kill", payload);
}

public void Nodex_OnTfUberDeployed(Event event, const char[] name, bool dontBroadcast)
{
    JSONObject payload = new JSONObject();
    if (!Nodex_SetPlayer(payload, "player", event.GetInt("userid")))
    {
        delete payload;
        return;
    }

    // There is none when the Medic was healing nobody.
    Nodex_SetPlayer(payload, "target", event.GetInt("targetid"));
    Nodex_SendEvent("tf:uber_deployed", payload);
}

/**
 * Adds the name the game's own event has for what killed.
 */
void Nodex_TfSetWeapon(JSONObject payload, Event event)
{
    char weapon[64];
    event.GetString("weapon", weapon, sizeof(weapon));
    if (weapon[0] != '\0')
    {
        payload.SetString("weapon", weapon);
    }
}

// ---------------------------------------------------------------------------------------------------------------------
// Buildings
public void Nodex_OnTfBuildingBuilt(Event event, const char[] name, bool dontBroadcast)
{
    int type     = event.GetInt("object");
    int building = event.GetInt("index");

    // Setting down a carried building sends the event again.
    if (type < 0 || type >= TF_BUILDINGS || !IsValidEntity(building) || GetEntProp(building, Prop_Send, "m_bCarryDeploy"))
    {
        return;
    }

    JSONObject payload = new JSONObject();
    if (!Nodex_SetPlayer(payload, "player", event.GetInt("userid")))
    {
        delete payload;
        return;
    }

    Nodex_SetOwned(payload, "building", Nodex_TfBuildingActor(building, type));
    Nodex_SendEvent("tf:building_built", payload);
}

public void Nodex_OnTfBuildingDestroyed(Event event, const char[] name, bool dontBroadcast)
{
    int type     = event.GetInt("objecttype");
    int building = event.GetInt("index");
    if (type < 0 || type >= TF_BUILDINGS || !IsValidEntity(building))
    {
        return;
    }

    JSONObject payload = new JSONObject();
    Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker"));
    // Buildings that are part of the map have no owner.
    Nodex_SetPlayer(payload, "owner", event.GetInt("userid"));
    Nodex_SetOwned(payload, "building", Nodex_TfBuildingActor(building, type));
    Nodex_TfSetWeapon(payload, event);
    Nodex_SendEvent("tf:building_destroyed", payload);
}

JSONObject Nodex_TfBuildingActor(int building, int type)
{
    JSONObject actor = new JSONObject();
    Nodex_SetId(actor, "entity", Nodex_EntityKey(building));
    actor.SetString("class", g_sTfBuildings[type]);
    return actor;
}

// ---------------------------------------------------------------------------------------------------------------------
// Objectives
public void Nodex_OnTfPointCaptured(Event event, const char[] name, bool dontBroadcast)
{
    int index = event.GetInt("cp");
    int point = -1;
    while ((point = FindEntityByClassname(point, "team_control_point")) != -1)
    {
        if (GetEntProp(point, Prop_Data, "m_iPointIndex") == index)
        {
            break;
        }
    }
    if (point == -1)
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

    Nodex_SetId(payload, "team", event.GetInt("team"));

    // Each character is the client index of someone who stood on the point.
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
    if (players.Length > 0)
    {
        payload.Set("players", players);
    }
    delete players;

    Nodex_SendEvent("objective_captured", payload);
}

public void Nodex_OnTfFlagEvent(Event event, const char[] name, bool dontBroadcast)
{
    // Unlike in most events, this is a client index.
    int client = event.GetInt("player");
    if (event.GetInt("eventtype") != TF_FLAG_CAPTURED || !Nodex_IsPlayer(client))
    {
        return;
    }

    JSONObject payload = new JSONObject();
    if (Nodex_TfIsMvm())
    {
        g_bTfBombDeployed = true;
        Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, true));
        Nodex_SendEvent("tf:mvm_bomb_deployed", payload);
        return;
    }

    // The event comes before the flag goes home, so it still has its carrier.
    int flag = -1;
    while ((flag = FindEntityByClassname(flag, "item_teamflag")) != -1)
    {
        if (GetEntProp(flag, Prop_Send, "m_nFlagStatus") == TF_FLAG_CARRIED && GetEntPropEnt(flag, Prop_Send, "m_hPrevOwner") == client)
        {
            break;
        }
    }
    if (flag == -1)
    {
        delete payload;
        return;
    }

    Nodex_SetId(payload, "objective", Nodex_EntityKey(flag));
    Nodex_SetId(payload, "team", GetClientTeam(client));

    JSONArray players = new JSONArray();
    Nodex_PushActor(players, Nodex_PlayerActor(client, true));
    Nodex_SetOwned(payload, "players", players);
    Nodex_SendEvent("objective_captured", payload);
}

// ---------------------------------------------------------------------------------------------------------------------
// Rounds
public void Nodex_OnTfRoundReset(Event event, const char[] name, bool dontBroadcast)
{
    // Everyone respawned without a winner, such as after mp_restartgame.
    if (!Nodex_TfIsMvm())
    {
        Nodex_EndRound(0, "restarted");
    }
}

public void Nodex_OnTfRoundActive(Event event, const char[] name, bool dontBroadcast)
{
    // While waiting for players the game plays a round that counts for nothing. Arena mode can send both events.
    if (!Nodex_TfIsMvm() && !GameRules_GetProp("m_bInWaitingForPlayers") && !g_bRoundOpen)
    {
        Nodex_StartRound();
    }
}

public void Nodex_OnTfRoundWin(Event event, const char[] name, bool dontBroadcast)
{
    int winner = event.GetInt("team");

    if (Nodex_TfIsMvm())
    {
        // The robots win as soon as the wave is lost. mvm_wave_failed only comes when everyone respawns.
        if (winner == TF_TEAM_BLU)
        {
            Nodex_TfWaveLost();
        }
        return;
    }

    int  number = event.GetInt("winreason");
    char reason[32];
    if (number > 0 && number < sizeof(g_sTfWinReasons))
    {
        strcopy(reason, sizeof(reason), g_sTfWinReasons[number]);
    }

    // The game added the point before it sent the event.
    JSONObject scores = new JSONObject();
    for (int team = TF_TEAM_RED; team <= TF_TEAM_BLU; team++)
    {
        char id[4];
        IntToString(team, id, sizeof(id));
        scores.SetInt(id, GetTeamScore(team));
    }

    // Nobody wins a stalemate.
    Nodex_EndRound(winner >= TF_TEAM_RED ? winner : 0, reason, scores);
}

// ---------------------------------------------------------------------------------------------------------------------
// Mann vs. Machine
public void Nodex_OnTfWaveBegin(Event event, const char[] name, bool dontBroadcast)
{
    g_bTfBombDeployed = false;
    Nodex_StartRound(Nodex_TfWaveAttributes());
}

public void Nodex_OnTfWaveComplete(Event event, const char[] name, bool dontBroadcast)
{
    Nodex_EndRound(TF_TEAM_RED, "wave_completed", _, Nodex_TfWaveAttributes());
}

public void Nodex_OnTfWaveFailed(Event event, const char[] name, bool dontBroadcast)
{
    // Also sent when a mission loads, when no round is being played.
    Nodex_TfWaveLost();
}

void Nodex_TfWaveLost()
{
    Nodex_EndRound(TF_TEAM_BLU, g_bTfBombDeployed ? "bomb_deployed" : "wave_failed", _, Nodex_TfWaveAttributes());
}

public void Nodex_OnTfMissionComplete(Event event, const char[] name, bool dontBroadcast)
{
    // The path of the mission's file, such as scripts/population/mvm_decoy_intermediate.pop.
    char mission[PLATFORM_MAX_PATH];
    event.GetString("mission", mission, sizeof(mission));
    ReplaceString(mission, sizeof(mission), "\\", "/");

    int start     = FindCharInString(mission, '/', true) + 1;
    int extension = FindCharInString(mission, '.', true);
    if (extension > start)
    {
        mission[extension] = '\0';
    }

    JSONObject payload = new JSONObject();
    if (mission[start] != '\0')
    {
        payload.SetString("mission", mission[start]);
    }
    Nodex_SendEvent("tf:mvm_mission_completed", payload);
}

public void Nodex_OnTfNpcHurt(Event event, const char[] name, bool dontBroadcast)
{
    // The game has no event that says who destroyed a tank. This one comes before the damage is taken, for everything
    // that is not a player.
    int entity = event.GetInt("entindex");
    if (event.GetInt("health") > event.GetInt("damageamount") || !IsValidEntity(entity))
    {
        return;
    }

    char classname[64];
    GetEntityClassname(entity, classname, sizeof(classname));

    int key = Nodex_EntityKey(entity);
    if (!StrEqual(classname, "tank_boss") || key == g_iTfDestroyedTank)
    {
        return;
    }
    g_iTfDestroyedTank = key;

    JSONObject payload = new JSONObject();
    Nodex_SetPlayer(payload, "attacker", event.GetInt("attacker_player"));
    Nodex_SetOwned(payload, "victim", Nodex_EntityActor(entity));
    Nodex_SendEvent("kill", payload);
}

/**
 * Writes which wave is being played, or prepared, and how many there are. Returns false outside Mann vs. Machine.
 */
bool Nodex_TfGetWave(int &wave, int &waves)
{
    int resource = Nodex_TfIsMvm() ? Nodex_TfObjectiveResource() : -1;
    if (resource == -1)
    {
        return false;
    }

    wave  = GetEntProp(resource, Prop_Send, "m_nMannVsMachineWaveCount");
    waves = GetEntProp(resource, Prop_Send, "m_nMannVsMachineMaxWaveCount");
    return wave > 0;
}

JSONObject Nodex_TfWaveAttributes()
{
    int wave, waves;
    if (!Nodex_TfGetWave(wave, waves))
    {
        return null;
    }

    JSONObject attributes = new JSONObject();
    attributes.SetInt("wave", wave);
    if (waves > 0)
    {
        // Left out in endless missions.
        attributes.SetInt("waves", waves);
    }
    return attributes;
}

// ---------------------------------------------------------------------------------------------------------------------
// The live world
void Nodex_TfWorld()
{
    // Mann vs. Machine keeps no score.
    bool mvm = Nodex_TfIsMvm();
    Nodex_AddWorldTeam(TF_TEAM_RED, "RED", "#b8383b", mvm ? NODEX_UNSET : GetTeamScore(TF_TEAM_RED));
    Nodex_AddWorldTeam(TF_TEAM_BLU, "BLU", "#5885a2", mvm ? NODEX_UNSET : GetTeamScore(TF_TEAM_BLU));

    char state[16];
    Nodex_TfRoundState(state, sizeof(state));

    any attributes[2] = { NODEX_UNSET, ... };
    int wave, waves;
    if (Nodex_TfGetWave(wave, waves))
    {
        attributes[0] = wave;
        if (waves > 0)
        {
            attributes[1] = waves;
        }
    }

    Nodex_SetWorldRound(state, Nodex_TfEndsAt(), attributes, sizeof(attributes));
}

void Nodex_TfRoundState(char[] state, int maxlen)
{
    int  number = GameRules_GetProp("m_iRoundState");
    char name[16];

    if (number <= TF_STATE_STARTGAME || GameRules_GetProp("m_bInWaitingForPlayers"))
    {
        name = "waiting";
    }
    else if (number == TF_STATE_PREROUND || number == TF_STATE_BETWEEN_ROUNDS || (number == TF_STATE_RUNNING && GameRules_GetProp("m_bInSetup")))
    {
        name = "setup";
    }
    else if (number == TF_STATE_RUNNING || number == TF_STATE_SUDDEN_DEATH)
    {
        // Arena mode plays its rounds as sudden death.
        name = GameRules_GetProp("m_bInOvertime") ? "overtime" : "running";
    }
    else
    {
        name = "ended";
    }

    strcopy(state, maxlen, name);
}

/**
 * Returns when the clock players see runs out, or NODEX_UNSET when none is running.
 */
any Nodex_TfEndsAt()
{
    int timer = -1;
    if (GameRules_GetProp("m_bPlayingKoth"))
    {
        // Each team has its own, and only that of the team holding the point runs.
        timer = GameRules_GetPropEnt("m_hRedKothTimer");
        if (!Nodex_TfIsRunning(timer))
        {
            timer = GameRules_GetPropEnt("m_hBlueKothTimer");
        }
    }
    else if (Nodex_TfObjectiveResource() != -1)
    {
        timer = GetEntProp(Nodex_TfObjectiveResource(), Prop_Send, "m_iTimerToShowInHUD");
    }

    if (!Nodex_TfIsRunning(timer))
    {
        return NODEX_UNSET;
    }

    float remaining = GetEntPropFloat(timer, Prop_Send, "m_flTimerEndTime") - GetGameTime();
    if (remaining <= 0.0)
    {
        return NODEX_UNSET;
    }

    // Game time and the wall clock don't tick together, so the result can be a second off without the clock changing.
    int endsAt = GetTime() + RoundToNearest(remaining);
    if (endsAt - g_iTfEndsAt > 1 || g_iTfEndsAt - endsAt > 1)
    {
        g_iTfEndsAt = endsAt;
    }
    return g_iTfEndsAt;
}

bool Nodex_TfIsRunning(int timer)
{
    return timer > 0 && IsValidEntity(timer) && HasEntProp(timer, Prop_Send, "m_flTimerEndTime")
        && !GetEntProp(timer, Prop_Send, "m_bTimerPaused") && !GetEntProp(timer, Prop_Send, "m_bIsDisabled");
}

bool Nodex_TfPlayer(int client, any[] record)
{
    if (Nodex_TfIsRobot(client))
    {
        // Robots don't respawn, and wait as spectators until the game uses them again.
        if (!IsPlayerAlive(client) || GetClientTeam(client) != TF_TEAM_BLU)
        {
            return false;
        }
        if (GetEntProp(client, Prop_Send, "m_bIsMiniBoss"))
        {
            record[g_iTfGiant] = true;
        }
    }

    // The true class and team. What a Spy is disguised as has properties of its own.
    int class = GetEntProp(client, Prop_Send, "m_iClass");
    if (class > 0 && class < sizeof(g_sTfClasses))
    {
        record[g_iTfClass] = Nodex_Text(g_sTfClasses[class]);
    }

    // Items change the maximum, which only the scoreboard's entity has.
    int resource = GetPlayerResourceEntity();
    if (resource != -1)
    {
        int maxHealth = GetEntProp(resource, Prop_Send, "m_iMaxHealth", _, client);
        if (maxHealth > 0)
        {
            record[NodexEntity_MaxHealth] = maxHealth;
        }
    }

    return true;
}

bool Nodex_TfBuilding(int entity, any[] record)
{
    // Not in the world while it is a blueprint or on an Engineer's shoulder.
    if (GetEntProp(entity, Prop_Send, "m_bPlacing") || GetEntProp(entity, Prop_Send, "m_bCarried"))
    {
        return false;
    }

    record[NodexEntity_Health]    = GetEntProp(entity, Prop_Send, "m_iHealth");
    record[NodexEntity_MaxHealth] = GetEntProp(entity, Prop_Send, "m_iMaxHealth");
    record[g_iTfLevel]            = GetEntProp(entity, Prop_Send, "m_iUpgradeLevel");
    Nodex_TfSetYaw(entity, record);
    return true;
}

bool Nodex_TfRocket(int entity, any[] record)
{
    Nodex_TfSetYaw(entity, record);
    return true;
}

bool Nodex_TfPipe(int entity, any[] record)
{
    // They tumble, so where they face says nothing.
    return true;
}

bool Nodex_TfTank(int entity, any[] record)
{
    int health                    = GetEntProp(entity, Prop_Data, "m_iHealth");
    record[NodexEntity_Alive]     = health > 0;
    record[NodexEntity_Health]    = health > 0 ? health : 0;
    record[NodexEntity_MaxHealth] = GetEntProp(entity, Prop_Data, "m_iMaxHealth");
    Nodex_TfSetYaw(entity, record);
    return true;
}

bool Nodex_TfControlPoint(int entity, any[] record)
{
    int resource = Nodex_TfObjectiveResource();
    int index    = GetEntProp(entity, Prop_Data, "m_iPointIndex");
    if (resource == -1 || index < 0 || index >= TF_MAX_CONTROL_POINTS || !GetEntProp(resource, Prop_Send, "m_bCPIsVisible", _, index))
    {
        return false;
    }

    // Maps with stages have the points of all of them.
    if (GetEntProp(resource, Prop_Send, "m_bPlayingMiniRounds") && !GetEntProp(resource, Prop_Send, "m_bInMiniRound", _, index))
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
    record[NodexEntity_Team]          = owner >= TF_TEAM_RED ? owner : NODEX_UNSET;
    record[NodexEntity_ObjectiveType] = Nodex_Text("control_point");
    record[NodexEntity_Locked]        = GetEntProp(resource, Prop_Send, "m_bCPLocked", _, index) != 0;
    record[NodexEntity_Progress]      = 0.0;

    int capturing                     = GetEntProp(resource, Prop_Send, "m_iCappingTeam", _, index);
    if (capturing >= TF_TEAM_RED)
    {
        // The game counts down the part that is left. The networked copy of it is only updated now and then.
        record[NodexEntity_Capturing] = capturing;
        record[NodexEntity_Progress]  = Nodex_Progress(1.0 - GetEntPropFloat(resource, Prop_Data, "m_flCapPercentages", index));
    }

    return true;
}

bool Nodex_TfFlag(int entity, any[] record)
{
    if (GetEntProp(entity, Prop_Send, "m_bDisabled"))
    {
        return false;
    }

    bool mvm = Nodex_TfIsMvm();
    if (mvm)
    {
        record[NodexEntity_Name] = Nodex_Text("Bomb");
    }
    record[NodexEntity_ObjectiveType] = Nodex_Text(mvm ? "bomb" : "flag");

    switch (GetEntProp(entity, Prop_Send, "m_nFlagStatus"))
    {
        case TF_FLAG_CARRIED:
        {
            record[NodexEntity_State] = Nodex_Text("carried");

            int carrier               = GetEntPropEnt(entity, Prop_Send, "m_hPrevOwner");
            if (Nodex_IsPlayer(carrier))
            {
                record[NodexEntity_Carrier] = Nodex_EntityKey(carrier);

                float position[3];
                GetClientAbsOrigin(carrier, position);
                Nodex_SetPosition(record, position);
            }
        }
        case TF_FLAG_DROPPED:
        {
            record[NodexEntity_State] = Nodex_Text("dropped");
        }
        default:
        {
            record[NodexEntity_State] = Nodex_Text("home");
        }
    }

    return true;
}

/**
 * The payload cart. The game's own entity for it is the one that watches the train on the tracks, so that is what is
 * tracked, and the train is what is shown.
 */
bool Nodex_TfPayload(int watcher, any[] record)
{
    if (GetEntProp(watcher, Prop_Data, "m_bDisabled"))
    {
        return false;
    }

    char trainName[128];
    GetEntPropString(watcher, Prop_Data, "m_iszTrain", trainName, sizeof(trainName));
    if (trainName[0] == '\0')
    {
        return false;
    }

    char name[128];
    int  train = -1;
    while ((train = FindEntityByClassname(train, "func_tracktrain")) != -1)
    {
        GetEntPropString(train, Prop_Data, "m_iName", name, sizeof(name));
        if (StrEqual(name, trainName, false))
        {
            break;
        }
    }

    // In maps with stages, the watchers of several can share a cart.
    int key = train == -1 ? 0 : Nodex_EntityKey(train);
    if (train == -1 || g_Sent.entities.FindValue(key, NodexEntity_Key) != -1)
    {
        return false;
    }

    record[NodexEntity_Key]           = key;
    record[NodexEntity_Class]         = Nodex_Text("func_tracktrain");
    record[NodexEntity_Name]          = Nodex_Text("Payload cart");
    record[NodexEntity_ObjectiveType] = Nodex_Text("payload");
    record[NodexEntity_Progress]      = Nodex_Progress(GetEntPropFloat(watcher, Prop_Send, "m_flTotalProgress"));

    float position[3];
    GetEntPropVector(train, Prop_Data, "m_vecAbsOrigin", position);
    Nodex_SetPosition(record, position);
    Nodex_TfSetYaw(train, record);
    return true;
}

void Nodex_TfSetYaw(int entity, any[] record)
{
    float angles[3];
    GetEntPropVector(entity, Prop_Data, "m_angAbsRotation", angles);
    record[NodexEntity_Yaw] = Nodex_Yaw(angles[1]);
}
