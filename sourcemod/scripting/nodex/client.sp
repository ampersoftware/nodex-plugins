/**
 * The client of the Nodex agent's plugins API.
 *
 * The agent writes the address of its plugins API and this server's token into cfg/sourcemod/nodex.cfg before each
 * start. Requests are sent one at a time, in the order they were made: one the agent cannot take yet (no answer, 429,
 * 5xx) is retried with backoff and holds back the ones after it, and one it refuses (any other 4xx) is dropped.
 */

#if defined _nodex_client_included
    #endinput
#endif
#define _nodex_client_included

#include <ripext>

// How long one request may take before it counts as failed.
#define NODEX_REQUEST_TIMEOUT_SECONDS 10
// The longest wait between two tries of a request the agent could not take yet; waits double from one second up to it.
#define NODEX_MAX_RETRY_SECONDS       30
// How many requests wait for the agent at most; a request made beyond it is dropped.
#define NODEX_MAX_QUEUED_REQUESTS     256

// A request waiting to be sent: the path under sm_nodex_url, the JSON body, and what it is, for the logs.
enum struct NodexRequest
{
    char       path[64];
    char       label[64];
    JSONObject body;
}

ConVar    g_cvUrl;
ConVar    g_cvToken;

// NodexRequests waiting to be sent, oldest first. The first is in flight while g_bSending is set.
ArrayList g_hQueue;
bool      g_bSending;
int       g_iRetrySeconds;
bool      g_bWarnedUnconfigured;

/**
 * Creates the client's cvars and queue. Call from OnPluginStart.
 */
void      Nodex_ClientStart()
{
    g_hQueue = new ArrayList(sizeof(NodexRequest));
}

/**
 * Sends what waited for the configuration. Call from OnConfigsExecuted.
 */
void Nodex_ClientConfigsExecuted()
{
    g_bWarnedUnconfigured = false;
    Nodex_ClientSendNext();
}

/**
 * Reports the event of type with payload, taking ownership of payload.
 */
void Nodex_SendEvent(const char[] type, JSONObject payload)
{
    JSONObject body = new JSONObject();
    body.SetString("type", type);
    body.Set("payload", payload);
    delete payload;

    char label[64];
    FormatEx(label, sizeof(label), "%s event", type);

    Nodex_Post("/v1/events", body, label);
}

/**
 * Queues a POST of body to path, taking ownership of body. label says what it is in the logs, such as "player_joined
 * event".
 */
void Nodex_Post(const char[] path, JSONObject body, const char[] label)
{
    if (!Nodex_ClientIsConfigured())
    {
        if (!g_bWarnedUnconfigured)
        {
            LogError("sm_nodex_url or sm_nodex_token is empty, nothing is sent to the agent (is cfg/sourcemod/nodex.cfg written by the agent?)");
            g_bWarnedUnconfigured = true;
        }

        delete body;
        return;
    }

    if (g_hQueue.Length >= NODEX_MAX_QUEUED_REQUESTS)
    {
        LogError("%d requests wait for the agent already, dropped the %s", NODEX_MAX_QUEUED_REQUESTS, label);
        delete body;
        return;
    }

    NodexRequest request;
    strcopy(request.path, sizeof(request.path), path);
    strcopy(request.label, sizeof(request.label), label);
    request.body = body;

    g_hQueue.PushArray(request);
    Nodex_ClientSendNext();
}

bool Nodex_ClientIsConfigured()
{
    char value[8];

    g_cvUrl.GetString(value, sizeof(value));
    if (value[0] == '\0')
    {
        return false;
    }

    g_cvToken.GetString(value, sizeof(value));
    return value[0] != '\0';
}

/**
 * Sends the oldest queued request, unless one is in flight or waits for a retry.
 */
void Nodex_ClientSendNext()
{
    if (g_bSending || g_hQueue.Length == 0 || !Nodex_ClientIsConfigured())
    {
        return;
    }

    NodexRequest queued;
    g_hQueue.GetArray(0, queued);

    char url[512];
    g_cvUrl.GetString(url, sizeof(url));

    int length = strlen(url);
    if (url[length - 1] == '/')
    {
        url[length - 1] = '\0';
    }
    StrCat(url, sizeof(url), queued.path);

    char token[256];
    g_cvToken.GetString(token, sizeof(token));

    HTTPRequest request = new HTTPRequest(url);
    request.SetHeader("Authorization", "Bearer %s", token);
    request.Timeout = NODEX_REQUEST_TIMEOUT_SECONDS;

    g_bSending      = true;
    // The request handle is freed by ripext; the body stays queued until the agent answered.
    request.Post(queued.body, Nodex_ClientOnResponse);
}

public void Nodex_ClientOnResponse(HTTPResponse response, any value, const char[] error)
{
    int          status = view_as<int>(response.Status);

    NodexRequest queued;
    g_hQueue.GetArray(0, queued);

    // Not reached, throttled, or failing: the agent may take it later.
    if (status == 0 || status == 429 || status >= 500)
    {
        if (g_iRetrySeconds == 0)
        {
            if (status == 0)
            {
                LogError("could not reach the agent with the %s, retrying: %s", queued.label, error);
            }
            else
            {
                LogError("the agent could not take the %s (HTTP %d), retrying", queued.label, status);
            }
        }

        g_iRetrySeconds = g_iRetrySeconds == 0 ? 1 : g_iRetrySeconds * 2;
        if (g_iRetrySeconds > NODEX_MAX_RETRY_SECONDS)
        {
            g_iRetrySeconds = NODEX_MAX_RETRY_SECONDS;
        }

        // Kept across map changes, so the queue never stalls; g_bSending holds the queue until it fires.
        CreateTimer(float(g_iRetrySeconds), Nodex_ClientOnRetryTimer);
        return;
    }

    // Anything else but a success is a request the agent will never take, such as one it does not validate (422) or
    // from a token that is not this server's current one (401).
    if (status < 200 || status >= 300)
    {
        LogError("the agent refused the %s (HTTP %d), dropped it", queued.label, status);
    }

    delete queued.body;
    g_hQueue.Erase(0);

    g_iRetrySeconds = 0;
    g_bSending      = false;
    Nodex_ClientSendNext();
}

public Action Nodex_ClientOnRetryTimer(Handle timer)
{
    g_bSending = false;
    Nodex_ClientSendNext();

    return Plugin_Stop;
}
