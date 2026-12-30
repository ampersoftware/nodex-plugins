// Copyright (c) 2026 Amper Software S.R.L.

/**
 * The live world: who and what is on the map right now. This file reads it, nodex/world_sync.sp sends it.
 *
 * The world is a list of records: one for each entity and team, and one for the round. A record is a row of cells, one
 * for each field its table describes, with the texts numbered by Nodex_Text. A field is therefore compared by comparing
 * cells, and JSON is written only for what changed.
 */

#if defined _nodex_world_included
    #endinput
#endif
#define _nodex_world_included

// The most entities the agent takes. The kinds that matter most come first.
#define NODEX_MAX_ENTITIES   256
// Fields a game can add to each entity and to the round.
#define NODEX_MAX_ATTRIBUTES 8

// The cell of a field that is left out. No field can have this value: as a number it is out of range for all of them,
// as a float it is not a number, and an entity reference is negative.
#define NODEX_UNSET          view_as<any>(0x7FFFFFFF)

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

    void Create()
    {
        this.teams    = new ArrayList(NodexTeam_Cells);
        this.round    = new ArrayList(NodexRound_Cells);
        this.entities = new ArrayList(NodexEntity_Cells);
    }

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

// The world as it was last read, which is what the agent was last sent.
NodexWorldState g_Sent;

// Between the start and the end of a map.
bool            g_bWorldRunning;

// How many maps were started. Tells what belongs to the map before, such as an answer about its world.
int             g_iMapCount;

// When the round's clock runs out, as last read.
int             g_iWorldEndsAt;

// Where each player was last alive, since a dead player's position is that of their camera.
int             g_iLastPositionUserId[MAXPLAYERS + 1];
float           g_vecLastPosition[MAXPLAYERS + 1][3];
float           g_flLastYaw[MAXPLAYERS + 1];

/**
 * Creates the tables. Call from OnPluginStart, before the game's adapter adds to them.
 */
void Nodex_WorldStart()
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

    g_Sent.Create();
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
 * Puts the entities of several classes in the world, as Nodex_TrackClass does for one.
 */
void Nodex_TrackClasses(const char[][] classnames, int count, NodexKind kind, NodexCollect collect)
{
    for (int i = 0; i < count; i++)
    {
        Nodex_TrackClass(classnames[i], kind, collect);
    }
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
 * Sets the round of the world being read. endsAt is a Unix time, NODEX_UNSET without a clock. attributes has count
 * values, in the order Nodex_AddRoundAttribute added them.
 */
void Nodex_SetWorldRound(const char[] state, any endsAt = NODEX_UNSET, const any[] attributes = {}, int count = 0)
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
 * Sets where record is.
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
    g_iMapCount++;
    g_bWorldRunning = true;

    // The texts can be forgotten now, because the next world is sent whole and compared with nothing.
    g_hTexts.Clear();
    g_hTextNumbers.Clear();
    g_Sent.Clear();
    Nodex_WorldSyncMapStart();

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

    if (g_Game.readWorld != INVALID_FUNCTION)
    {
        Call_StartFunction(null, g_Game.readWorld);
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
    Call_StartFunction(null, g_Game.completePlayer);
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

/**
 * Describes a cell of a record in fields. parent is empty for a field of the record itself.
 */
void Nodex_AddField(ArrayList fields, const char[] parent, const char[] key, NodexFieldType type, int cell)
{
    NodexField field;
    strcopy(field.parent, sizeof(field.parent), parent);
    strcopy(field.key, sizeof(field.key), key);
    field.type = type;
    field.cell = cell;
    fields.PushArray(field);
}
