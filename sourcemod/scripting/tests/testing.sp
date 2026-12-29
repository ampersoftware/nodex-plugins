// Copyright (c) 2026 Amper Software S.R.L.

/**
 * What the tests of the plugin share. Include it after nodex.sp.
 */

#include <sptest>
#include <sptest/ripext>
#include <sdktools>

#define TEST_URL   "http://agent.test:8080"
#define TEST_TOKEN "1.secret"

// Properties of the game rules, by name. Zero until a test sets them.
StringMap g_hFakeGameRules;
int       g_iFakeScores[4];
int       g_iFakeTeams[4] = { -1, ... };
char      g_sFakeModels[MAXPLAYERS + 1][64];
int       g_iFakePlayerResource = -1;
float     g_flFakeYaw[MAXPLAYERS + 1];

// The game's own state that sptest has no model of.
public void __sptest_setup_nodex()
{
    g_hFakeGameRules = new StringMap();
    SPTest_MockNativeIfUsed("GameRules_GetProp", Fake_GameRulesGetProp);
    SPTest_MockNativeIfUsed("GameRules_GetPropEnt", Fake_GameRulesGetPropEnt);
    SPTest_MockNativeIfUsed("GameRules_GetPropFloat", Fake_GameRulesGetPropFloat);
    SPTest_MockNativeIfUsed("GetTeamScore", Fake_GetTeamScore);
    SPTest_MockNativeIfUsed("GetTeamEntity", Fake_GetTeamEntity);
    SPTest_MockNativeIfUsed("GetClientModel", Fake_GetClientModel);
    SPTest_MockNativeIfUsed("GetPlayerResourceEntity", Fake_GetPlayerResourceEntity);
    SPTest_MockNativeIfUsed("GetClientEyeAngles", Fake_GetClientEyeAngles);
    SPTest_MockNativeIfUsed("ProcessTargetString", Fake_ProcessTargetString);
}

any Fake_GameRulesGetProp(const char[] prop, int size, int element)
{
    any value;
    g_hFakeGameRules.GetValue(prop, value);
    return value;
}

int Fake_GameRulesGetPropEnt(const char[] prop, int element)
{
    int entity = -1;
    g_hFakeGameRules.GetValue(prop, entity);
    return entity;
}

float Fake_GameRulesGetPropFloat(const char[] prop, int element)
{
    float value;
    g_hFakeGameRules.GetValue(prop, value);
    return value;
}

int Fake_GetTeamEntity(int team)
{
    return g_iFakeTeams[team];
}

int Fake_GetClientModel(int client, char[] model, int maxlen)
{
    return strcopy(model, maxlen, g_sFakeModels[client]);
}

int Fake_GetTeamScore(int team)
{
    return g_iFakeScores[team];
}

int Fake_GetPlayerResourceEntity()
{
    return g_iFakePlayerResource;
}

bool Fake_GetClientEyeAngles(int client, float angles[3])
{
    angles[1] = g_flFakeYaw[client];
    return true;
}

// Finds one player by their exact name.
int Fake_ProcessTargetString(const char[] pattern, int admin, int[] targets, int maxTargets, int flags, char[] name, int maxlen, bool &isTranslation)
{
    char candidate[MAX_NAME_LENGTH];
    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsClientInGame(client) && GetClientName(client, candidate, sizeof(candidate)) && StrEqual(candidate, pattern))
        {
            targets[0] = client;
            return 1;
        }
    }

    return -1;
}

stock void Configure()
{
    SPTest_SetConVar("sm_nodex_url", TEST_URL);
    SPTest_SetConVar("sm_nodex_token", TEST_TOKEN);

    // The world is sent on its own, so that the requests a test counts are the events it caused. A test of the world
    // turns it on.
    g_bWorldSending = true;
}

// Connects a human player with a small Steam account id (1 to 99), so the test can tell their SteamID64.
stock int ConnectPlayer(const char[] name, int accountId)
{
    return SPTest_ConnectClient(name, ClientKind_Human, accountId);
}

// Writes the SteamID64 of a small account id: 76561197960265728 is the SteamID64 of account 0.
stock void SteamId64(int accountId, char[] buffer, int maxlen)
{
    FormatEx(buffer, maxlen, "765611979602657%02d", 28 + accountId);
}

stock void GetEventType(int index, char[] type, int maxlen)
{
    JSONObject body = view_as<JSONObject>(RIPExtFake_GetRequestData(index));
    if (!body.HasKey("type") || !body.GetString("type", type, maxlen))
    {
        type[0] = '\0';
    }
    delete body;
}

// Compares the payload of an event, as RIPExt sends it: encoded by jansson with no flags, so with a space after ':' and
// ','. An index of -1 is the last request.
stock void AssertEvent(int index, const char[] type, const char[] expected)
{
    char actualType[64];
    GetEventType(index, actualType, sizeof(actualType));
    SPTest_AssertStrEquals(type, actualType, "type of request #%d", index);

    JSONObject body    = view_as<JSONObject>(RIPExtFake_GetRequestData(index));
    JSON       payload = body.Get("payload");
    char       actual[4096];
    payload.ToString(actual, sizeof(actual));
    delete payload;
    delete body;

    SPTest_AssertStrEquals(expected, actual, "payload of request #%d", index);
}

stock void AssertBodyContains(int index, const char[] part)
{
    char body[8192];
    RIPExtFake_GetRequestBody(index, body, sizeof(body));
    SPTest_Assert(StrContains(body, part) != -1, "expected request #%d to contain %s, its body is %s", index, part, body);
}

stock void AssertBodyLacks(int index, const char[] part)
{
    char body[8192];
    RIPExtFake_GetRequestBody(index, body, sizeof(body));
    SPTest_Assert(StrContains(body, part) == -1, "expected request #%d not to contain %s, its body is %s", index, part, body);
}

stock void AssertPlayerBody(int index, const char[] type, const char[] name, int accountId)
{
    char id[32];
    SteamId64(accountId, id, sizeof(id));

    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"player\": {\"id\": \"%s\", \"name\": \"%s\"}}", id, name);
    AssertEvent(index, type, expected);
}

// Answers everything waiting, and what that lets through.
stock void Drain()
{
    while (RIPExtFake_WaitingCount() > 0)
    {
        Respond(204);
    }
}

// Returns how many events of type were sent.
stock int CountEvents(const char[] type)
{
    int  count;
    char sent[64];
    for (int i = 0; i < RIPExtFake_RequestCount(); i++)
    {
        GetEventType(i, sent, sizeof(sent));
        if (StrEqual(sent, type))
        {
            count++;
        }
    }

    return count;
}

stock void FirePlayerDisconnect(int userId, const char[] name, const char[] reason = "")
{
    Event event = CreateEvent("player_disconnect");
    event.SetInt("userid", userId);
    event.SetString("name", name);
    event.SetString("reason", reason);
    event.Fire();
}

// Answers the oldest request waiting for the agent, running the plugin's callback. A status of 0 is no answer: the
// request fails with error, as cURL fails one that cannot reach the agent.
stock void Respond(int status, const char[] error = "")
{
    if (status == 0)
    {
        RIPExtFake_RespondError(error);
        return;
    }

    RIPExtFake_Respond(view_as<HTTPStatus>(status));
}

stock void AssertRequestUrl(int index, const char[] expected)
{
    char url[512];
    RIPExtFake_GetRequestURL(index, url, sizeof(url));
    SPTest_AssertStrEquals(expected, url, "url of request #%d", index);
}

stock void Say(int client, const char[] message)
{
    OnClientSayCommand_Post(client, "say", message);
}

stock void Reload()
{
    OnPluginEnd();
    LoadLate();
}

// What a newly loaded plugin starts from, and SourceMod calls in the middle of a map.
stock void LoadLate()
{
    g_iRound       = 0;
    g_bRoundOpen   = false;
    g_bRoundsKnown = false;
    g_bLoadedLate  = true;
    OnMapStart();
}

#define ALICE "{\"entity\": \"-2147483647\", \"class\": \"player\", \"id\": \"76561197960265729\", \"name\": \"Alice\", \"team\": \"2\"}"
#define BOB   "{\"entity\": \"-2147483646\", \"class\": \"player\", \"id\": \"76561197960265730\", \"name\": \"Bob\", \"team\": \"3\"}"

int        g_iAlice;
int        g_iBob;

// Alice on team 2 and Bob on team 3, with nothing waiting. Skips the test in other games than game and other.
stock void Setup(const char[] game = "tf", const char[] other = "")
{
    if (!StrEqual(g_Game.id, game) && !StrEqual(g_Game.id, other))
    {
        SPTest_Skip("only %s%s%s has this", game, other[0] == '\0' ? "" : " and ", other);
    }

    Configure();
    g_iAlice = ConnectPlayer("Alice", 1);
    g_iBob   = ConnectPlayer("Bob", 2);
    ChangeClientTeam(g_iAlice, 2);
    ChangeClientTeam(g_iBob, 3);
    SetEntProp(g_iAlice, Prop_Send, "m_iClass", 3);
    SetEntProp(g_iBob, Prop_Send, "m_iClass", 9);
    Drain();
}

// Puts a weapon in the hands of client, as the game does: in its slot and in the list of all of them.
stock int GiveSlotWeapon(int client, const char[] classname, int slot, int clip = -1, int ammoType = -1)
{
    int place;
    while (GetEntPropEnt(client, Prop_Send, "m_hMyWeapons", place) > 0)
    {
        place++;
    }

    // An item number of its own, since that is how sptest knows the slot.
    int item = 1000 + client * 10 + place;
    SPTest_DefineItem(item, slot);
    int weapon = SPTest_CreateEntity(classname);
    SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", item);
    SetEntProp(weapon, Prop_Send, "m_iClip1", clip);
    SetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType", ammoType);
    EquipPlayerWeapon(client, weapon);
    SetEntPropEnt(client, Prop_Send, "m_hMyWeapons", weapon, place);
    return weapon;
}

stock Event DeathEvent(int victim, int attacker, const char[] weapon)
{
    Event event = CreateEvent("player_death");
    event.SetInt("userid", victim == 0 ? 0 : GetClientUserId(victim));
    event.SetInt("attacker", attacker == 0 ? 0 : GetClientUserId(attacker));
    event.SetInt("assister", -1);
    event.SetString("weapon", weapon);
    return event;
}

stock void Fire(const char[] name)
{
    Event event = CreateEvent(name);
    event.Fire();
}

stock void FireSpawn(int client)
{
    Event event = CreateEvent("player_spawn");
    event.SetInt("userid", GetClientUserId(client));
    event.Fire();
}

stock int ConnectRobot(const char[] name)
{
    int robot = SPTest_ConnectClient(name, ClientKind_Bot);
    ChangeClientTeam(robot, 3);
    SetEntProp(robot, Prop_Send, "m_iClass", 1);
    return robot;
}

stock void PlayMvm(int wave, int waves)
{
    g_hFakeGameRules.SetValue("m_bPlayingMannVsMachine", 1);
    int resource = SPTest_CreateEntity("tf_objective_resource");
    SetEntProp(resource, Prop_Send, "m_nMannVsMachineWaveCount", wave);
    SetEntProp(resource, Prop_Send, "m_nMannVsMachineMaxWaveCount", waves);
}

stock void SetAlive(int client, int health)
{
    SetEntProp(client, Prop_Send, "m_lifeState", health > 0 ? 0 : 2);
    SetEntProp(client, Prop_Send, "m_iHealth", health);
    SPTest_AssertEquals(health > 0, IsPlayerAlive(client), "life of client %d", client);
}

stock void StartWorld()
{
    Setup();
    g_hFakeGameRules.SetValue("m_iRoundState", TF_STATE_RUNNING);
    g_bWorldSending = false;
}

// Lets the plugin look at the world once, and returns how many requests that made.
stock int Tick()
{
    int before = RIPExtFake_RequestCount();
    SPTest_Advance(0.21);
    return RIPExtFake_RequestCount() - before;
}

stock void AssertWorld(const char[] method, const char[] expected)
{
    char actual[8192];
    RIPExtFake_GetRequestMethod(-1, actual, sizeof(actual));
    SPTest_AssertStrEquals(method, actual);
    AssertRequestUrl(-1, TEST_URL... "/v1/world");
    RIPExtFake_GetRequestBody(-1, actual, sizeof(actual));
    SPTest_AssertStrEquals(expected, actual);
}
