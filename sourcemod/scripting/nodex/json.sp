// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Building JSON. What is unknown is left out of everything sent to the agent, so most of these do nothing for an empty
 * value.
 */

#if defined _nodex_json_included
    #endinput
#endif
#define _nodex_json_included

/**
 * Sets key of into to value, taking ownership of value. Does nothing when value is null.
 */
void Nodex_SetOwned(JSONObject into, const char[] key, JSON value)
{
    if (value != null)
    {
        into.Set(key, value);
        delete value;
    }
}

/**
 * Sets key of into to value, taking ownership of value. Does nothing when value is null or has no keys.
 */
void Nodex_SetNonEmptyObject(JSONObject into, const char[] key, JSONObject value)
{
    if (value != null && value.Size > 0)
    {
        into.Set(key, value);
    }
    delete value;
}

/**
 * Sets key of into to text. Does nothing when text is empty.
 */
void Nodex_SetNonEmptyString(JSONObject into, const char[] key, const char[] text)
{
    if (text[0] != '\0')
    {
        into.SetString(key, text);
    }
}

/**
 * Sets key of into to an id. Ids are always strings, also when they are numbers.
 */
void Nodex_SetId(JSONObject into, const char[] key, int id)
{
    char text[16];
    IntToString(id, text, sizeof(text));
    into.SetString(key, text);
}

/**
 * Sets key of into to the id of team. Does nothing when team is 0, which is no team.
 */
void Nodex_SetTeam(JSONObject into, const char[] key, int team)
{
    if (team != 0)
    {
        Nodex_SetId(into, key, team);
    }
}

/**
 * Adds value to into, taking ownership of value.
 */
void Nodex_PushOwned(JSONArray into, JSON value)
{
    into.Push(value);
    delete value;
}
