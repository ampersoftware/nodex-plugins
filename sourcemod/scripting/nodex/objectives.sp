// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Control points and captures in the games that keep their state in an objective resource: Team Fortress 2 and Day of
 * Defeat.
 */

#if defined _nodex_objectives_included
    #endinput
#endif
#define _nodex_objectives_included

// The most control points a map can have.
#define NODEX_MAX_CONTROL_POINTS 8

// A reference to the entity, which is looked up again when it is gone.
int g_iObjectiveResource = INVALID_ENT_REFERENCE;

/**
 * Returns the entity that holds the state of the objectives, or -1. classname is the game's name for it.
 */
int Nodex_FindObjectiveResource(const char[] classname)
{
    int entity = EntRefToEntIndex(g_iObjectiveResource);
    if (entity == INVALID_ENT_REFERENCE)
    {
        entity               = FindEntityByClassname(-1, classname);
        g_iObjectiveResource = entity == -1 ? INVALID_ENT_REFERENCE : EntIndexToEntRef(entity);
    }

    return entity;
}

/**
 * Completes the record of the control point entity, whose number in resource is index: its name, owner and who is
 * capturing it. Returns false when players can't see it.
 */
bool Nodex_ReadControlPoint(int entity, int resource, int index, any[] record)
{
    if (resource == -1 || index < 0 || index >= NODEX_MAX_CONTROL_POINTS || !GetEntProp(resource, Prop_Send, "m_bCPIsVisible", _, index))
    {
        return false;
    }

    record[NodexEntity_ObjectiveType] = Nodex_Text("control_point");

    char name[128];
    GetEntPropString(entity, Prop_Data, "m_iszPrintName", name, sizeof(name));
    if (name[0] != '\0')
    {
        record[NodexEntity_Name] = Nodex_Text(name);
    }

    int owner                = GetEntProp(resource, Prop_Send, "m_iOwner", _, index);
    record[NodexEntity_Team] = owner >= NODEX_TEAM_FIRST ? owner : NODEX_UNSET;

    int capturing            = GetEntProp(resource, Prop_Send, "m_iCappingTeam", _, index);
    if (capturing >= NODEX_TEAM_FIRST)
    {
        record[NodexEntity_Capturing] = capturing;
    }

    return true;
}

/**
 * Reports that team captured the control point entity, from the game's event about it.
 */
void Nodex_SendPointCaptured(Event event, int entity, int team)
{
    char name[128];
    event.GetString("cpname", name, sizeof(name));

    // Each character is a client index.
    char cappers[MAXPLAYERS + 1];
    event.GetString("cappers", cappers, sizeof(cappers));

    JSONArray players = new JSONArray();
    for (int i = 0; cappers[i] != '\0'; i++)
    {
        if (Nodex_IsPlayer(cappers[i]))
        {
            Nodex_PushOwned(players, Nodex_PlayerActor(cappers[i], true));
        }
    }

    Nodex_SendObjectiveCaptured(entity, name, team, players);
}

/**
 * Reports that players of team captured the objective entity. name can be empty. players is owned by this function.
 */
void Nodex_SendObjectiveCaptured(int entity, const char[] name, int team, JSONArray players)
{
    JSONObject payload = new JSONObject();
    Nodex_SetId(payload, "objective", Nodex_EntityKey(entity));
    Nodex_SetNonEmptyString(payload, "name", name);
    Nodex_SetId(payload, "team", team);
    if (players.Length > 0)
    {
        payload.Set("players", players);
    }
    delete players;

    Nodex_SendEvent("objective_captured", payload);
}
