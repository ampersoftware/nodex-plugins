// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Keeps the agent's copy of the live world up to date. Only the latest state matters, so it is sent apart from the events
 * and nothing of it is ever queued.
 *
 * Five times a second the world is read again and compared with the last one the agent accepted. The difference is sent
 * as a JSON Merge Patch, or all of it when the agent has none.
 */

#if defined _nodex_world_sync_included
    #endinput
#endif
#define _nodex_world_sync_included

#define NODEX_WORLD_INTERVAL        0.2
// How long to wait after the agent refused a change it was sent.
#define NODEX_WORLD_REFUSED_SECONDS 30

// The last world the agent accepted, and the mode the map was last in.
NodexWorldState g_Accepted;
char            g_sWorldMode[32];

// Whether the agent needs all of it, and whether it refused even that.
bool            g_bWorldFull;
bool            g_bWorldRefused;
// Whether a request is out, and whether the last one had all of it.
bool            g_bWorldSending;
bool            g_bWorldFullSent;
bool            g_bWorldFailureLogged;
float           g_flWorldNextTry;
int             g_iWorldRetrySeconds;

/**
 * Starts sending the world, if the game's adapter supports it. Call from OnPluginStart, after the adapter was started.
 */
void Nodex_WorldSyncStart()
{
    g_Accepted.Create();

    if (g_Game.completePlayer == INVALID_FUNCTION)
    {
        return;
    }

    Nodex_Produce("world");
    CreateTimer(NODEX_WORLD_INTERVAL, Nodex_OnWorldTimer, _, TIMER_REPEAT);
}

/**
 * Makes the next world be sent whole. An answer still on its way is about the map before, and is ignored.
 */
void Nodex_WorldSyncMapStart()
{
    g_Accepted.Clear();
    g_bWorldFull          = true;
    g_bWorldRefused       = false;
    g_bWorldFailureLogged = false;
    g_iWorldRetrySeconds  = 0;
    g_flWorldNextTry      = 0.0;
}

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

    JSONObject body = Nodex_WorldBody(g_bWorldFull);
    if (body.Size > 0)
    {
        g_bWorldSending  = true;
        g_bWorldFullSent = g_bWorldFull;

        Nodex_DebugRequest(NODEX_DEBUG_WORLD, g_bWorldFull ? "PUT" : "PATCH", "/v1/world", body);

        HTTPRequest request = Nodex_ClientRequest("/v1/world");
        if (g_bWorldFull)
        {
            request.Put(body, Nodex_OnWorldResponse, g_iMapCount);
        }
        else
        {
            request.Patch(body, Nodex_OnWorldResponse, g_iMapCount);
        }
    }

    delete body;
    return Plugin_Continue;
}

/**
 * Returns all of the world, or what changed since the one the agent accepted, which is empty when nothing did.
 */
JSONObject Nodex_WorldBody(bool full)
{
    JSONObject body = new JSONObject();
    if (full)
    {
        body.SetString("map", g_sMap);
        Nodex_SetNonEmptyString(body, "mode", g_sWorldMode);
    }

    Nodex_SetNonEmptyObject(body, "teams", Nodex_Difference(g_hTeamFields, full ? null : g_Accepted.teams, g_Sent.teams));
    Nodex_SetNonEmptyObject(body, "round", Nodex_RoundDifference(full ? null : g_Accepted.round, g_Sent.round));

    JSONObject entities = Nodex_Difference(g_hEntityFields, full ? null : g_Accepted.entities, g_Sent.entities);
    if (full)
    {
        // Required, also when there are none.
        Nodex_SetOwned(body, "entities", entities);
    }
    else
    {
        Nodex_SetNonEmptyObject(body, "entities", entities);
    }

    return body;
}

/**
 * Returns the fields of the round in now that differ from before. before is null to return all of them.
 */
JSONObject Nodex_RoundDifference(ArrayList before, ArrayList now)
{
    JSONObject changes = new JSONObject();
    if (now.Length == 0)
    {
        return changes;
    }

    any newer[NODEX_MAX_CELLS];
    any older[NODEX_MAX_CELLS] = { NODEX_UNSET, ... };
    now.GetArray(0, newer);
    if (before != null && before.Length > 0)
    {
        before.GetArray(0, older);
    }

    Nodex_WriteRecord(changes, g_hRoundFields, older, newer);
    return changes;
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
        IntToString(newer[0], key, sizeof(key));
        Nodex_SetNonEmptyObject(changes, key, record);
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

public void Nodex_OnWorldResponse(HTTPResponse response, any map, const char[] error)
{
    g_bWorldSending = false;

    int status      = view_as<int>(response.Status);
    Nodex_DebugResponse(NODEX_DEBUG_WORLD, "world", status, error);

    // About the map before: the new one is sent whole anyway.
    if (map != g_iMapCount)
    {
        return;
    }

    if (Nodex_IsSuccess(status))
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

    if (status == 409 || Nodex_IsRetryable(status))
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

        g_iWorldRetrySeconds = Nodex_NextRetrySeconds(g_iWorldRetrySeconds);
        g_flWorldNextTry     = GetTickedTime() + float(g_iWorldRetrySeconds);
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
