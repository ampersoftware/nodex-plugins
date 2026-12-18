/**
 * Nodex: reports what happens in the game to the Nodex agent running the server.
 *
 * Reports players joining and leaving, and chat, as events through the agent client in nodex/client.sp.
 */

#include <sourcemod>

#pragma semicolon 1
#pragma newdecls required

#include "nodex/client.sp"

#define PLUGIN_VERSION "0.1.0"

// Room for a SteamID64.
#define MAX_ID_LENGTH  32

public Plugin myinfo =
{
    name        = "Nodex",
    author      = "Amper Software",
    description = "Reports players and chat to the Nodex agent",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/ampersoftware/nodex-plugins"
};

// The players whose join was reported, by client index: their userid (0 for none), name and SteamID64.
// A userid survives a map change, so a player reconnecting into the next map is not reported again.
int  g_iUserId[MAXPLAYERS + 1];
char g_sName[MAXPLAYERS + 1][MAX_NAME_LENGTH];
char g_sId[MAXPLAYERS + 1][MAX_ID_LENGTH];

public void OnPluginStart()
{
    g_cvUrl   = CreateConVar("sm_nodex_url", "", "Address of the Nodex agent's plugins API. Written by the agent.", FCVAR_PROTECTED | FCVAR_DONTRECORD);
    g_cvToken = CreateConVar("sm_nodex_token", "", "This server's token for the Nodex agent. Written by the agent.", FCVAR_PROTECTED | FCVAR_DONTRECORD);

    // The agent creates the file, so SourceMod is not asked to.
    AutoExecConfig(false, "nodex");

    CreateConVar("sm_nodex_version", PLUGIN_VERSION, "Nodex plugin version", FCVAR_NOTIFY | FCVAR_DONTRECORD);

    HookEvent("player_disconnect", Nodex_OnPlayerDisconnect);

    // After a reload the agent already knows the players in game: remember them so their leave is reported, without
    // reporting their join a second time.
    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsClientInGame(client) && IsClientAuthorized(client) && !IsFakeClient(client))
        {
            Nodex_RememberPlayer(client);
        }
    }

    Nodex_ClientStart();
}

public void OnConfigsExecuted()
{
    Nodex_ClientConfigsExecuted();
}

public void OnClientPostAdminCheck(int client)
{
    if (IsFakeClient(client) || g_iUserId[client] == GetClientUserId(client))
    {
        return;
    }

    Nodex_RememberPlayer(client);
    Nodex_SendEvent("player_joined", Nodex_PlayerPayload(client));
}

public void Nodex_OnPlayerDisconnect(Event event, const char[] name, bool dontBroadcast)
{
    int client = Nodex_FindReportedClient(event.GetInt("userid"));
    if (client == 0)
    {
        return;
    }

    char playerName[MAX_NAME_LENGTH];
    event.GetString("name", playerName, sizeof(playerName));
    if (playerName[0] != '\0')
    {
        strcopy(g_sName[client], sizeof(g_sName[]), playerName);
    }

    JSONObject payload = Nodex_PlayerPayload(client);

    // Such as "Disconnect by user.", a kick or a timeout. The game may send a localization token such as
    // "#TF_Idle_kicked", which is passed on as it is.
    char reason[128];
    event.GetString("reason", reason, sizeof(reason));
    if (TrimString(reason) > 0)
    {
        payload.SetString("reason", reason);
    }

    Nodex_SendEvent("player_left", payload);
    Nodex_ForgetPlayer(client);
}

public void OnClientSayCommand_Post(int client, const char[] command, const char[] sArgs)
{
    // Covers the console and bots, whose join is never reported.
    if (g_iUserId[client] == 0 || g_iUserId[client] != GetClientUserId(client))
    {
        return;
    }

    // Silent chat triggers are hidden from the other players, so they are not chat.
    if (sArgs[0] == '/' && IsChatTrigger())
    {
        return;
    }

    char message[2048];
    strcopy(message, sizeof(message), sArgs);
    if (TrimString(message) == 0)
    {
        return;
    }

    GetClientName(client, g_sName[client], sizeof(g_sName[]));

    JSONObject payload = Nodex_PlayerPayload(client);
    payload.SetString("message", message);
    payload.SetBool("team_only", StrEqual(command, "say_team"));
    Nodex_SendEvent("chat_message", payload);
}

/**
 * Records client as a player whose join was reported.
 */
void Nodex_RememberPlayer(int client)
{
    g_iUserId[client] = GetClientUserId(client);
    GetClientName(client, g_sName[client], sizeof(g_sName[]));

    if (!GetClientAuthId(client, AuthId_SteamID64, g_sId[client], sizeof(g_sId[]), true))
    {
        g_sId[client][0] = '\0';
    }
}

void Nodex_ForgetPlayer(int client)
{
    g_iUserId[client]  = 0;
    g_sName[client][0] = '\0';
    g_sId[client][0]   = '\0';
}

/**
 * Returns the client the player of userid was reported in, or 0 when their join was not reported.
 */
int Nodex_FindReportedClient(int userId)
{
    for (int client = 1; client <= MaxClients; client++)
    {
        if (g_iUserId[client] == userId)
        {
            return client;
        }
    }

    return 0;
}

/**
 * Returns the player as the agent reads them: their name and, once Steam validated it, their SteamID64.
 */
JSONObject Nodex_PlayerPayload(int client)
{
    JSONObject payload = new JSONObject();
    payload.SetString("name", g_sName[client]);

    if (g_sId[client][0] != '\0')
    {
        payload.SetString("id", g_sId[client]);
    }

    return payload;
}
