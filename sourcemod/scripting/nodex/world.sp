// Copyright (c) 2026 Amper Software S.R.L.

/**
 * The live world: who and what is on the map right now. Only the latest state matters, so it is sent apart from the
 * events and nothing of it is ever queued.
 *
 * The world is a list of records: one for each entity and team, and one for the round. A record is a row of cells, one
 * for each field its table describes, with the texts numbered by Nodex_Text. A field is therefore compared by comparing
 * cells, and JSON is written only for what changed.
 *
 * Five times a second the world is read again and compared with the last one the agent accepted. The difference is sent
 * as a JSON Merge Patch, or all of it when the agent has none.
 */

#if defined _nodex_world_included
    #endinput
#endif
#define _nodex_world_included

#define NODEX_WORLD_INTERVAL        0.2
// The most entities the agent takes. The kinds that matter most come first.
#define NODEX_MAX_ENTITIES          256
// Fields a game can add to each entity and to the round.
#define NODEX_MAX_ATTRIBUTES        8
// How long to wait after the agent refused a change it was sent.
#define NODEX_WORLD_REFUSED_SECONDS 30

// The cell of a field that is left out. No field can have this value: as a number it is out of range for all of them,
// as a float it is not a number, and an entity reference is negative.
#define NODEX_UNSET                 view_as<any>(0x7FFFFFFF)

// How a field's cell is written.
enum NodexFieldType
{
    NodexField_Int,
    NodexField_Float,
    NodexField_Bool,
    // The number of a text, from Nodex_Text.
    NodexField_Text,
    // An id that is a number, written as a string.
    NodexField_Id,
    // A Unix time, written as RFC 3339.
    NodexField_Time,
    // Three cells with whole numbers.
    NodexField_Position
}

// A field of a record: the object it is in (empty for the record itself), its name and its cell. The fields of one
// object must follow one another in their table.
enum struct NodexField
{
    char           parent[16];
    char           key[32];
    NodexFieldType type;
    int            cell;
}

// The kinds of the protocol, in the order they are sent when there are too many entities.
enum NodexKind
{
    NodexKind_Player,
    NodexKind_Objective,
    NodexKind_Building,
    NodexKind_Vehicle,
    NodexKind_Projectile,
    NodexKind_Npc,
    NodexKind_Item,
    NodexKind_Count
}

char g_sKinds[][] = { "player", "objective", "building", "vehicle", "projectile", "npc", "item" };

// The cells of an entity. The first cell of every record is its key.
enum
{
    NodexEntity_Key,
    NodexEntity_Kind,
    NodexEntity_Class,
    NodexEntity_PlayerName,
    NodexEntity_PlayerId,
    NodexEntity_Bot,
    NodexEntity_Name,
    NodexEntity_Team,
    NodexEntity_Position,
    NodexEntity_Yaw = NodexEntity_Position + 3,
    NodexEntity_Alive,
    NodexEntity_Health,
    NodexEntity_MaxHealth,
    NodexEntity_ObjectiveType,
    NodexEntity_Capturing,
    NodexEntity_Progress,
    NodexEntity_Locked,
    NodexEntity_State,
    NodexEntity_Site,
    NodexEntity_Carrier,
    NodexEntity_Attributes,
    NodexEntity_Cells = NodexEntity_Attributes + NODEX_MAX_ATTRIBUTES
}

enum
{
    NodexTeam_Key,
    NodexTeam_Name,
    NodexTeam_Color,
    NodexTeam_Score,
    NodexTeam_Cells
}

enum
{
    NodexRound_Key,
    NodexRound_Number,
    NodexRound_State,
    NodexRound_EndsAt,
    NodexRound_Attributes,
    NodexRound_Cells = NodexRound_Attributes + NODEX_MAX_ATTRIBUTES
}

// Room for any record.
#define NODEX_MAX_CELLS 32

// Completes an entity whose kind, class, team and position are set. Returns false to leave it out.
typedef NodexCollect = function bool(int entity, any[] record);

enum struct NodexTrackedClass
{
    char         classname[64];
    NodexKind    kind;
    NodexCollect collect;
}

// The records of one state of the world.
enum struct NodexWorldState
{
    ArrayList teams;
    ArrayList round;
    ArrayList entities;

    void      Create(){
        this.teams    = new ArrayList(NodexTeam_Cells);
        this.round    = new ArrayList(NodexRound_Cells);
        this.entities = new ArrayList(NodexEntity_Cells); }

void Clear()
{
    this.teams.Clear();
    this.round.Clear();
    this.entities.Clear();
}
}

ArrayList       g_hTeamFields;
ArrayList       g_hRoundFields;
ArrayList       g_hEntityFields;
int             g_iEntityAttributes;
int             g_iRoundAttributes;

// The classes the game's adapter wants in the world, their index by name, and the entities of them: a reference and the
// index of its class.
ArrayList       g_hTrackedClasses;
StringMap       g_hTrackedClassIndex;
ArrayList       g_hTracked;

// The texts used on this map, and their number by text.
ArrayList       g_hTexts;
StringMap       g_hTextNumbers;

// The last world the agent accepted, and the one it was last sent.
NodexWorldState g_Accepted;
NodexWorldState g_Sent;
char            g_sWorldMode[32];

// Between the start and the end of a map.
bool            g_bWorldRunning;
// Whether the agent needs all of it, and whether it refused even that.
bool            g_bWorldFull;
bool            g_bWorldRefused;
bool            g_bWorldSending;
bool            g_bWorldFullSent;
bool            g_bWorldFailureLogged;
// Goes up with every map, to tell an answer about the world of the map before.
int             g_iWorldGeneration;
float           g_flWorldNextTry;
int             g_iWorldRetrySeconds;
// When the round's clock runs out, as last read.
int             g_iWorldEndsAt;

// Where each player was last alive, since a dead player's position is that of their camera.
int             g_iLastPositionUserId[MAXPLAYERS + 1];
float           g_vecLastPosition[MAXPLAYERS + 1][3];
float           g_flLastYaw[MAXPLAYERS + 1];

/**
 * Creates the tables. Call from OnPluginStart, before the game's adapter adds to them.
 */
void            Nodex_WorldStart()
{
    g_hTeamFields = new ArrayList(sizeof(NodexField));
    Nodex_AddField(g_hTeamFields, "", "name", NodexField_Text, NodexTeam_Name);
    Nodex_AddField(g_hTeamFields, "", "color", NodexField_Text, NodexTeam_Color);
    Nodex_AddField(g_hTeamFields, "", "score", NodexField_Int, NodexTeam_Score);

    g_hRoundFields = new ArrayList(sizeof(NodexField));
    Nodex_AddField(g_hRoundFields, "", "number", NodexField_Int, NodexRound_Number);
    Nodex_AddField(g_hRoundFields, "", "state", NodexField_Text, NodexRound_State);
    Nodex_AddField(g_hRoundFields, "", "ends_at", NodexField_Time, NodexRound_EndsAt);

    g_hEntityFields = new ArrayList(sizeof(NodexField));
    Nodex_AddField(g_hEntityFields, "", "kind", NodexField_Text, NodexEntity_Kind);
    Nodex_AddField(g_hEntityFields, "", "class", NodexField_Text, NodexEntity_Class);
    Nodex_AddField(g_hEntityFields, "", "name", NodexField_Text, NodexEntity_Name);
    Nodex_AddField(g_hEntityFields, "", "bot", NodexField_Bool, NodexEntity_Bot);
    Nodex_AddField(g_hEntityFields, "", "team", NodexField_Id, NodexEntity_Team);
    Nodex_AddField(g_hEntityFields, "", "position", NodexField_Position, NodexEntity_Position);
    Nodex_AddField(g_hEntityFields, "", "yaw", NodexField_Int, NodexEntity_Yaw);
    Nodex_AddField(g_hEntityFields, "", "alive", NodexField_Bool, NodexEntity_Alive);
    Nodex_AddField(g_hEntityFields, "", "health", NodexField_Int, NodexEntity_Health);
    Nodex_AddField(g_hEntityFields, "", "max_health", NodexField_Int, NodexEntity_MaxHealth);
    Nodex_AddField(g_hEntityFields, "player", "id", NodexField_Text, NodexEntity_PlayerId);
    Nodex_AddField(g_hEntityFields, "player", "name", NodexField_Text, NodexEntity_PlayerName);
    Nodex_AddField(g_hEntityFields, "objective", "type", NodexField_Text, NodexEntity_ObjectiveType);
    Nodex_AddField(g_hEntityFields, "objective", "capturing", NodexField_Id, NodexEntity_Capturing);
    Nodex_AddField(g_hEntityFields, "objective", "progress", NodexField_Float, NodexEntity_Progress);
    Nodex_AddField(g_hEntityFields, "objective", "locked", NodexField_Bool, NodexEntity_Locked);
    Nodex_AddField(g_hEntityFields, "objective", "state", NodexField_Text, NodexEntity_State);
    Nodex_AddField(g_hEntityFields, "objective", "site", NodexField_Text, NodexEntity_Site);
    Nodex_AddField(g_hEntityFields, "objective", "carrier", NodexField_Id, NodexEntity_Carrier);

    g_iEntityAttributes  = 0;
    g_iRoundAttributes   = 0;

    g_hTrackedClasses    = new ArrayList(sizeof(NodexTrackedClass));
    g_hTrackedClassIndex = new StringMap();
    g_hTracked           = new ArrayList(2);
    g_hTexts             = new ArrayList(ByteCountToCells(MAX_NAME_LENGTH));
    g_hTextNumbers       = new StringMap();

    g_Accepted.Create();
    g_Sent.Create();
}

/**
 * Starts keeping the world, if the game's adapter supports it. Call from OnPluginStart, after the adapter was started.
 */
void Nodex_WorldEnable()
{
    if (g_Game.player == INVALID_FUNCTION)
    {
        return;
    }

    Nodex_Produce("world");
    CreateTimer(NODEX_WORLD_INTERVAL, Nodex_OnWorldTimer, _, TIMER_REPEAT);
}

// ---------------------------------------------------------------------------------------------------------------------
// For the game's adapter

/**
 * Puts the entities of classname in the world, as kind. collect runs at every update for each of them.
 */
void Nodex_TrackClass(const char[] classname, NodexKind kind, NodexCollect collect)
{
    NodexTrackedClass tracked;
    strcopy(tracked.classname, sizeof(tracked.classname), classname);
    tracked.kind    = kind;
    tracked.collect = collect;

    g_hTrackedClassIndex.SetValue(classname, g_hTrackedClasses.PushArray(tracked));
}

/**
 * Adds a field to the attributes of entities, returning its cell in their record. Call from the adapter's start.
 */
int Nodex_AddEntityAttribute(const char[] key, NodexFieldType type)
{
    if (g_iEntityAttributes >= NODEX_MAX_ATTRIBUTES)
    {
        ThrowError("entities have %d attributes at most", NODEX_MAX_ATTRIBUTES);
    }

    int cell = NodexEntity_Attributes + g_iEntityAttributes++;
    Nodex_AddField(g_hEntityFields, "attributes", key, type, cell);
    return cell;
}

/**
 * Adds a field to the attributes of the round, returning its place in the attributes given to Nodex_SetWorldRound.
 */
int Nodex_AddRoundAttribute(const char[] key, NodexFieldType type)
{
    if (g_iRoundAttributes >= NODEX_MAX_ATTRIBUTES)
    {
        ThrowError("the round has %d attributes at most", NODEX_MAX_ATTRIBUTES);
    }

    Nodex_AddField(g_hRoundFields, "attributes", key, type, NodexRound_Attributes + g_iRoundAttributes);
    return g_iRoundAttributes++;
}

/**
 * Adds a team to the world being read. color is "#rrggbb", score NODEX_UNSET when none is kept.
 */
void Nodex_AddWorldTeam(int team, const char[] name, const char[] color, any score)
{
    any record[NodexTeam_Cells];
    record[NodexTeam_Key]   = team;
    record[NodexTeam_Name]  = Nodex_Text(name);
    record[NodexTeam_Color] = Nodex_Text(color);
    record[NodexTeam_Score] = score;
    g_Sent.teams.PushArray(record);
}

/**
 * Sets the round of the world being read. endsAt is a Unix time, NODEX_UNSET without a clock. attributes are in the
 * order Nodex_AddRoundAttribute added them.
 */
void Nodex_SetWorldRound(const char[] state, any endsAt, const any[] attributes, int count)
{
    any record[NodexRound_Cells] = { NODEX_UNSET, ... };
    record[NodexRound_Key]       = 0;
    record[NodexRound_State]     = Nodex_Text(state);
    record[NodexRound_EndsAt]    = endsAt;

    if (g_bRoundsKnown)
    {
        // Between two rounds, the world shows the one decided until the game gets ready for the next.
        bool current              = g_bRoundOpen || (g_iRound > 0 && StrEqual(state, "ended"));
        record[NodexRound_Number] = current ? g_iRound : g_iRound + 1;
    }

    for (int i = 0; i < count; i++)
    {
        record[NodexRound_Attributes + i] = attributes[i];
    }

    g_Sent.round.PushArray(record);
}

/**
 * Returns the number that stands for text in a record. It means nothing on the next map.
 */
int Nodex_Text(const char[] text)
{
    int number;
    if (!g_hTextNumbers.GetValue(text, number))
    {
        number = g_hTexts.PushString(text);
        g_hTextNumbers.SetValue(text, number);
    }

    return number;
}

/**
 * Returns degrees as a whole number from 0 to 359.
 */
int Nodex_Yaw(float degrees)
{
    int yaw = RoundToNearest(degrees) % 360;
    return yaw < 0 ? yaw + 360 : yaw;
}

/**
 * Returns a part of a whole, from 0 to 1, in steps of 1/64. Steps keep it from changing at every update, and these have
 * an exact and therefore short decimal form.
 */
float Nodex_Progress(float progress)
{
    if (progress <= 0.0)
    {
        return 0.0;
    }

    return progress >= 1.0 ? 1.0 : float(RoundToNearest(progress * 64.0)) / 64.0;
}

/**
 * Sets where entity is and faces in record.
 */
void Nodex_SetPosition(any[] record, const float position[3])
{
    for (int axis = 0; axis < 3; axis++)
    {
        // Whole units are far smaller than anything on a map, and keep the updates small.
        record[NodexEntity_Position + axis] = RoundToNearest(position[axis]);
    }
}

/**
 * Sets where record faces to where entity does.
 */
void Nodex_SetYaw(int entity, any[] record)
{
    float angles[3];
    GetEntPropVector(entity, Prop_Data, "m_angAbsRotation", angles);
    record[NodexEntity_Yaw] = Nodex_Yaw(angles[1]);
}

/**
 * Sets the life and health of something that is not a player in record.
 */
void Nodex_SetHealth(int entity, any[] record)
{
    int health                    = GetEntProp(entity, Prop_Data, "m_iHealth");
    record[NodexEntity_Alive]     = health > 0;
    record[NodexEntity_Health]    = health > 0 ? health : 0;
    record[NodexEntity_MaxHealth] = GetEntProp(entity, Prop_Data, "m_iMaxHealth");
}

/**
 * Shows an entity as it is. For what tumbles, or has no direction.
 */
bool Nodex_CollectPlain(int entity, any[] record)
{
    return true;
}

/**
 * Returns the Unix time at which the game's clock reaches gameTime, or NODEX_UNSET when it already has.
 */
any Nodex_EndsAt(float gameTime)
{
    float remaining = gameTime - GetGameTime();
    if (remaining <= 0.0)
    {
        return NODEX_UNSET;
    }

    // Game time and the wall clock don't tick together, so the result can be a second off without the clock changing.
    int endsAt = GetTime() + RoundToNearest(remaining);
    if (endsAt - g_iWorldEndsAt > 1 || g_iWorldEndsAt - endsAt > 1)
    {
        g_iWorldEndsAt = endsAt;
    }
    return g_iWorldEndsAt;
}

// ---------------------------------------------------------------------------------------------------------------------
// The map

void Nodex_WorldMapStart()
{
    // An answer still on its way is about the map before.
    g_iWorldGeneration++;
    g_bWorldRunning       = true;
    g_bWorldFull          = true;
    g_bWorldRefused       = false;
    g_bWorldFailureLogged = false;
    g_iWorldRetrySeconds  = 0;
    g_flWorldNextTry      = 0.0;

    // The texts can be forgotten now, because the next world is sent whole and compared with nothing.
    g_hTexts.Clear();
    g_hTextNumbers.Clear();
    g_Accepted.Clear();
    g_Sent.Clear();

    // The entities already there, such as after a reload.
    g_hTracked.Clear();
    NodexTrackedClass tracked;
    for (int i = 0; i < g_hTrackedClasses.Length; i++)
    {
        g_hTrackedClasses.GetArray(i, tracked);

        int entity = -1;
        while ((entity = FindEntityByClassname(entity, tracked.classname)) != -1)
        {
            Nodex_Track(entity, tracked.classname);
        }
    }
}

void Nodex_WorldMapEnd()
{
    g_bWorldRunning = false;
}

public void OnEntityCreated(int entity, const char[] classname)
{
    // Entities are created before OnMapStart too, which looks for them itself.
    if (g_bWorldRunning)
    {
        Nodex_Track(entity, classname);
    }
}

void Nodex_Track(int entity, const char[] classname)
{
    int class;
    if (!g_hTrackedClassIndex.GetValue(classname, class))
    {
        return;
    }

    // Forwards of other plugins can create entities while OnMapStart looks for them, which then come twice.
    int key = Nodex_EntityKey(entity);
    if (g_hTracked.FindValue(key, 0) != -1)
    {
        return;
    }

    int row[2];
    row[0] = key;
    row[1] = class;
    g_hTracked.PushArray(row);
}

// ---------------------------------------------------------------------------------------------------------------------
// Reading the world

/**
 * Reads the world into g_Sent.
 */
void Nodex_ReadWorld()
{
    g_Sent.Clear();

    if (g_Game.world != INVALID_FUNCTION)
    {
        Call_StartFunction(null, g_Game.world);
        Call_Finish();
    }

    for (int client = 1; client <= MaxClients; client++)
    {
        if (Nodex_IsPlayer(client))
        {
            Nodex_ReadPlayer(client);
        }
    }

    // Forget the entities that are gone.
    for (int i = g_hTracked.Length - 1; i >= 0; i--)
    {
        if (EntRefToEntIndex(g_hTracked.Get(i, 0)) == INVALID_ENT_REFERENCE)
        {
            g_hTracked.Erase(i);
        }
    }

    NodexTrackedClass tracked;
    for (NodexKind kind = NodexKind_Objective; kind < NodexKind_Count; kind++)
    {
        for (int i = 0; i < g_hTracked.Length; i++)
        {
            g_hTrackedClasses.GetArray(g_hTracked.Get(i, 1), tracked);
            if (tracked.kind != kind)
            {
                continue;
            }
            if (g_Sent.entities.Length >= NODEX_MAX_ENTITIES)
            {
                return;
            }

            Nodex_ReadEntity(EntRefToEntIndex(g_hTracked.Get(i, 0)), tracked);
        }
    }
}

void Nodex_ReadPlayer(int client)
{
    any  record[NodexEntity_Cells] = { NODEX_UNSET, ... };
    bool alive                     = IsPlayerAlive(client);

    record[NodexEntity_Key]        = Nodex_EntityKey(client);
    record[NodexEntity_Kind]       = Nodex_Text(g_sKinds[NodexKind_Player]);
    record[NodexEntity_Class]      = Nodex_Text("player");
    record[NodexEntity_Alive]      = alive;
    record[NodexEntity_Health]     = alive ? GetClientHealth(client) : 0;

    char name[MAX_NAME_LENGTH];
    GetClientName(client, name, sizeof(name));
    record[NodexEntity_PlayerName] = Nodex_Text(name);

    if (IsFakeClient(client))
    {
        record[NodexEntity_Bot] = true;
    }
    else
    {
        char id[MAX_ID_LENGTH];
        Nodex_GetPlayerId(client, id, sizeof(id));
        if (id[0] != '\0')
        {
            record[NodexEntity_PlayerId] = Nodex_Text(id);
        }
    }

    int team = GetClientTeam(client);
    if (team != 0)
    {
        record[NodexEntity_Team] = team;
    }

    int userId = GetClientUserId(client);
    if (alive || g_iLastPositionUserId[client] != userId)
    {
        g_iLastPositionUserId[client] = userId;
        GetClientAbsOrigin(client, g_vecLastPosition[client]);

        float angles[3];
        GetClientEyeAngles(client, angles);
        g_flLastYaw[client] = angles[1];
    }
    Nodex_SetPosition(record, g_vecLastPosition[client]);
    record[NodexEntity_Yaw] = Nodex_Yaw(g_flLastYaw[client]);

    bool include;
    Call_StartFunction(null, g_Game.player);
    Call_PushCell(client);
    Call_PushArrayEx(record, sizeof(record), SM_PARAM_COPYBACK);
    Call_Finish(include);

    if (include && g_Sent.entities.Length < NODEX_MAX_ENTITIES)
    {
        g_Sent.entities.PushArray(record);
    }
}

void Nodex_ReadEntity(int entity, NodexTrackedClass tracked)
{
    any record[NodexEntity_Cells] = { NODEX_UNSET, ... };
    record[NodexEntity_Key]       = Nodex_EntityKey(entity);
    record[NodexEntity_Kind]      = Nodex_Text(g_sKinds[tracked.kind]);
    record[NodexEntity_Class]     = Nodex_Text(tracked.classname);

    int team                      = Nodex_EntityTeam(entity);
    if (team != 0)
    {
        record[NodexEntity_Team] = team;
    }

    // The absolute origin, because that of a networked entity is relative to what it is attached to.
    float position[3];
    GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", position);
    Nodex_SetPosition(record, position);

    bool include;
    Call_StartFunction(null, tracked.collect);
    Call_PushCell(entity);
    Call_PushArrayEx(record, sizeof(record), SM_PARAM_COPYBACK);
    Call_Finish(include);

    if (include)
    {
        g_Sent.entities.PushArray(record);
    }
}

// ---------------------------------------------------------------------------------------------------------------------
// Sending it
public Action Nodex_OnWorldTimer(Handle timer)
{
    if (!g_bWorldRunning || g_bWorldRefused || g_bWorldSending || GetTickedTime() < g_flWorldNextTry || !Nodex_ClientIsConfigured())
    {
        return Plugin_Continue;
    }

    Nodex_ReadWorld();

    // Another mode is another game, so the world starts over.
    char mode[sizeof(g_sWorldMode)];
    Nodex_GetMode(mode, sizeof(mode));
    if (!StrEqual(mode, g_sWorldMode))
    {
        strcopy(g_sWorldMode, sizeof(g_sWorldMode), mode);
        g_bWorldFull = true;
    }

    JSONObject body = g_bWorldFull ? Nodex_FullWorld() : Nodex_WorldPatch();
    if (body.Size > 0)
    {
        g_bWorldSending  = true;
        g_bWorldFullSent = g_bWorldFull;

        Nodex_DebugRequest(NODEX_DEBUG_WORLD, g_bWorldFull ? "PUT" : "PATCH", "/v1/world", body);

        HTTPRequest request = Nodex_ClientRequest("/v1/world");
        if (g_bWorldFull)
        {
            request.Put(body, Nodex_OnWorldResponse, g_iWorldGeneration);
        }
        else
        {
            request.Patch(body, Nodex_OnWorldResponse, g_iWorldGeneration);
        }
    }

    delete body;
    return Plugin_Continue;
}

JSONObject Nodex_FullWorld()
{
    JSONObject body = new JSONObject();
    body.SetString("map", g_sMap);
    if (g_sWorldMode[0] != '\0')
    {
        body.SetString("mode", g_sWorldMode);
    }

    if (g_Sent.teams.Length > 0)
    {
        Nodex_SetOwned(body, "teams", Nodex_Difference(g_hTeamFields, null, g_Sent.teams));
    }

    JSONObject round = Nodex_RoundDifference(false);
    if (round.Size > 0)
    {
        body.Set("round", round);
    }
    delete round;

    // Required, also when there are none.
    Nodex_SetOwned(body, "entities", Nodex_Difference(g_hEntityFields, null, g_Sent.entities));
    return body;
}

/**
 * Returns what changed since the world the agent accepted, empty when nothing did.
 */
JSONObject Nodex_WorldPatch()
{
    JSONObject body  = new JSONObject();

    JSONObject teams = Nodex_Difference(g_hTeamFields, g_Accepted.teams, g_Sent.teams);
    if (teams.Size > 0)
    {
        body.Set("teams", teams);
    }
    delete teams;

    JSONObject round = Nodex_RoundDifference(true);
    if (round.Size > 0)
    {
        body.Set("round", round);
    }
    delete round;

    JSONObject entities = Nodex_Difference(g_hEntityFields, g_Accepted.entities, g_Sent.entities);
    if (entities.Size > 0)
    {
        body.Set("entities", entities);
    }
    delete entities;

    return body;
}

JSONObject Nodex_RoundDifference(bool patch)
{
    JSONObject round = new JSONObject();
    if (g_Sent.round.Length == 0)
    {
        return round;
    }

    any now[NODEX_MAX_CELLS];
    any before[NODEX_MAX_CELLS] = { NODEX_UNSET, ... };
    g_Sent.round.GetArray(0, now);
    if (patch && g_Accepted.round.Length > 0)
    {
        g_Accepted.round.GetArray(0, before);
    }

    Nodex_WriteRecord(round, g_hRoundFields, before, now);
    return round;
}

/**
 * Returns the records of now that differ from before, by key, with null for those that are gone. before is null to
 * return all of them.
 */
JSONObject Nodex_Difference(ArrayList fields, ArrayList before, ArrayList now)
{
    JSONObject changes = new JSONObject();
    char       key[16];
    any        newer[NODEX_MAX_CELLS];

    for (int i = 0; i < now.Length; i++)
    {
        any older[NODEX_MAX_CELLS] = { NODEX_UNSET, ... };
        now.GetArray(i, newer);

        int index = before == null ? -1 : before.FindValue(newer[0], 0);
        if (index != -1)
        {
            before.GetArray(index, older);
        }

        JSONObject record = new JSONObject();
        Nodex_WriteRecord(record, fields, older, newer);
        if (record.Size > 0)
        {
            IntToString(newer[0], key, sizeof(key));
            changes.Set(key, record);
        }
        delete record;
    }

    for (int i = 0; before != null && i < before.Length; i++)
    {
        int gone = before.Get(i, 0);
        if (now.FindValue(gone, 0) == -1)
        {
            IntToString(gone, key, sizeof(key));
            changes.SetNull(key);
        }
    }

    return changes;
}

/**
 * Writes the fields that differ between two rows to into.
 */
void Nodex_WriteRecord(JSONObject into, ArrayList fields, const any[] before, const any[] now)
{
    NodexField field;
    char       parent[sizeof(NodexField::parent)];
    JSONObject nested;

    for (int i = 0; i < fields.Length; i++)
    {
        fields.GetArray(i, field);

        bool same = now[field.cell] == before[field.cell];
        if (field.type == NodexField_Position)
        {
            same = same && now[field.cell + 1] == before[field.cell + 1] && now[field.cell + 2] == before[field.cell + 2];
        }
        if (same)
        {
            continue;
        }

        if (!StrEqual(field.parent, parent))
        {
            Nodex_SetOwned(into, parent, nested);
            strcopy(parent, sizeof(parent), field.parent);
            nested = new JSONObject();
        }

        Nodex_WriteField(nested == null ? into : nested, field, now);
    }

    Nodex_SetOwned(into, parent, nested);
}

void Nodex_WriteField(JSONObject into, NodexField field, const any[] record)
{
    any value = record[field.cell];
    if (value == NODEX_UNSET)
    {
        into.SetNull(field.key);
        return;
    }

    switch (field.type)
    {
        case NodexField_Int:
        {
            into.SetInt(field.key, value);
        }
        case NodexField_Float:
        {
            into.SetFloat(field.key, value);
        }
        case NodexField_Bool:
        {
            into.SetBool(field.key, value);
        }
        case NodexField_Text:
        {
            char text[MAX_NAME_LENGTH];
            g_hTexts.GetString(value, text, sizeof(text));
            into.SetString(field.key, text);
        }
        case NodexField_Id:
        {
            Nodex_SetId(into, field.key, value);
        }
        case NodexField_Time:
        {
            char time[32];
            Nodex_FormatTime(value, time, sizeof(time));
            into.SetString(field.key, time);
        }
        case NodexField_Position:
        {
            JSONArray position = new JSONArray();
            for (int axis = 0; axis < 3; axis++)
            {
                position.PushInt(record[field.cell + axis]);
            }
            Nodex_SetOwned(into, field.key, position);
        }
    }
}

public void Nodex_OnWorldResponse(HTTPResponse response, any generation, const char[] error)
{
    g_bWorldSending = false;

    int status      = view_as<int>(response.Status);
    Nodex_DebugResponse(NODEX_DEBUG_WORLD, "world", status, error);

    // About the map before: the new one is sent whole anyway.
    if (generation != g_iWorldGeneration)
    {
        return;
    }

    if (status >= 200 && status < 300)
    {
        NodexWorldState accepted;
        accepted              = g_Sent;
        g_Sent                = g_Accepted;
        g_Accepted            = accepted;

        g_bWorldFull          = false;
        g_bWorldFailureLogged = false;
        g_iWorldRetrySeconds  = 0;
        return;
    }

    // The agent has no world to change, such as after it restarted.
    if (status == 409 && !g_bWorldFullSent)
    {
        g_bWorldFull = true;
        return;
    }

    if (status == 0 || status == 409 || status == 429 || status >= 500)
    {
        if (!g_bWorldFailureLogged)
        {
            LogError("the agent could not take the world (HTTP %d%s%s), trying again", status, error[0] == '\0' ? "" : ": ", error);
            g_bWorldFailureLogged = true;
        }

        // Without a clear answer the patch may have been applied, and what it added would never be removed.
        if (status != 429)
        {
            g_bWorldFull = true;
        }

        g_iWorldRetrySeconds = g_iWorldRetrySeconds == 0 ? 1 : g_iWorldRetrySeconds * 2;
        if (g_iWorldRetrySeconds > NODEX_MAX_RETRY_SECONDS)
        {
            g_iWorldRetrySeconds = NODEX_MAX_RETRY_SECONDS;
        }
        g_flWorldNextTry = GetTickedTime() + float(g_iWorldRetrySeconds);
        return;
    }

    if (g_bWorldFullSent)
    {
        LogError("the agent refused the world (HTTP %d), it is not sent until the next map", status);
        g_bWorldRefused = true;
        return;
    }

    LogError("the agent refused a change of the world (HTTP %d), sending all of it in %d seconds", status, NODEX_WORLD_REFUSED_SECONDS);
    g_bWorldFull     = true;
    g_flWorldNextTry = GetTickedTime() + float(NODEX_WORLD_REFUSED_SECONDS);
}

void Nodex_AddField(ArrayList fields, const char[] parent, const char[] key, NodexFieldType type, int cell)
{
    NodexField field;
    strcopy(field.parent, sizeof(field.parent), parent);
    strcopy(field.key, sizeof(field.key), key);
    field.type = type;
    field.cell = cell;
    fields.PushArray(field);
}
