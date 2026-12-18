#include "nodex.sp"
#include <sptest>
#include <sptest/ripext>
#include <sdktools>

#define TEST_URL   "http://agent.test:8080"
#define TEST_TOKEN "1.secret"

void Configure()
{
    SPTest_SetConVar("sm_nodex_url", TEST_URL);
    SPTest_SetConVar("sm_nodex_token", TEST_TOKEN);
}

// Connects a human player with a small Steam account id (1 to 99), so the test can tell their SteamID64.
int ConnectPlayer(const char[] name, int accountId)
{
    return SPTest_ConnectClient(name, ClientKind_Human, accountId);
}

// Writes the SteamID64 of a small account id: 76561197960265728 is the SteamID64 of account 0.
void SteamId64(int accountId, char[] buffer, int maxlen)
{
    FormatEx(buffer, maxlen, "765611979602657%02d", 28 + accountId);
}

// Bodies are compared as RIPExt sends them: encoded by jansson with no flags, so with a space after ':' and ','.
void AssertBody(int index, const char[] expected)
{
    char body[1024];
    RIPExtFake_GetRequestBody(index, body, sizeof(body));
    SPTest_AssertStrEquals(expected, body, "body of request #%d", index);
}

void AssertBodyContains(int index, const char[] part)
{
    char body[1024];
    RIPExtFake_GetRequestBody(index, body, sizeof(body));
    SPTest_Assert(StrContains(body, part) != -1, "expected request #%d to contain %s, its body is %s", index, part, body);
}

void AssertPlayerBody(int index, const char[] type, const char[] name, int accountId)
{
    char id[32];
    SteamId64(accountId, id, sizeof(id));

    char expected[512];
    FormatEx(expected, sizeof(expected), "{\"type\": \"%s\", \"payload\": {\"name\": \"%s\", \"id\": \"%s\"}}", type, name, id);
    AssertBody(index, expected);
}

void FirePlayerDisconnect(int userId, const char[] name, const char[] reason = "")
{
    Event event = CreateEvent("player_disconnect");
    event.SetInt("userid", userId);
    event.SetString("name", name);
    event.SetString("reason", reason);
    event.Fire();
}

// Answers the oldest request waiting for the agent, running the plugin's callback. A status of 0 is no answer: the
// request fails with error, as cURL fails one that cannot reach the agent.
void Respond(int status, const char[] error = "")
{
    if (status == 0)
    {
        RIPExtFake_RespondError(error);
        return;
    }

    RIPExtFake_Respond(view_as<HTTPStatus>(status));
}

void AssertRequestUrl(int index, const char[] expected)
{
    char url[512];
    RIPExtFake_GetRequestURL(index, url, sizeof(url));
    SPTest_AssertStrEquals(expected, url, "url of request #%d", index);
}

int g_iTimeoutSet;

// The fake does not record a request's timeout, so the test catches what the plugin sets.
void Fake_HTTPRequestTimeoutSet(HTTPRequest request, int timeout)
{
    g_iTimeoutSet = timeout;
}

void Say(int client, const char[] message)
{
    OnClientSayCommand_Post(client, "say", message);
}

bool IsTrimmed(int c)
{
    // '\t', '\n', '\v', '\f' and '\r' are 9 to 13.
    return c == ' ' || (c >= '\t' && c <= '\r');
}

// ---------------------------------------------------------------------------------------------------------------------
// Startup
public void Test_CreatesItsConVars()
{
    SPTest_AssertConVar("sm_nodex_url", "");
    SPTest_AssertConVar("sm_nodex_token", "");
    SPTest_AssertConVar("sm_nodex_version", PLUGIN_VERSION);
}

public void Test_SendsNothingWithoutPlayers()
{
    Configure();
    SPTest_Advance(5.0);

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

// ---------------------------------------------------------------------------------------------------------------------
// Joins
public void Test_ReportsAPlayerJoining()
{
    Configure();

    ConnectPlayer("Alice", 1);

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
    AssertPlayerBody(0, "player_joined", "Alice", 1);
}

public void Test_PostsEventsToTheAgentWithTheToken()
{
    Configure();
    SPTest_MockNative("HTTPRequest.Timeout.set", Fake_HTTPRequestTimeoutSet);

    ConnectPlayer("Alice", 1);

    RIPExtFake_AssertRequested("POST", TEST_URL... "/v1/events");
    AssertRequestUrl(0, TEST_URL... "/v1/events");

    char authorization[512];
    SPTest_Assert(RIPExtFake_GetRequestHeader(0, "Authorization", authorization, sizeof(authorization)), "the request sends an Authorization header");
    SPTest_AssertStrEquals("Bearer " ... TEST_TOKEN, authorization);
    SPTest_AssertEquals(10, g_iTimeoutSet, "timeout in seconds");
}

public void Test_IgnoresATrailingSlashInTheUrl()
{
    Configure();
    SPTest_SetConVar("sm_nodex_url", TEST_URL... "/");

    ConnectPlayer("Alice", 1);

    AssertRequestUrl(0, TEST_URL... "/v1/events");
}

public void Test_NeverReportsBots()
{
    Configure();

    int bot = SPTest_ConnectClient("Bot", ClientKind_Bot);
    Say(bot, "hello");
    FirePlayerDisconnect(GetClientUserId(bot), "Bot");

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

public void Test_ReportsAJoinOnlyOnceAcrossMapChanges()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    // The game runs OnClientPostAdminCheck again for every player carried into the next map.
    SPTest_StartMap("ctf_2fort");
    OnClientPostAdminCheck(client);

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_ReportsANewPlayerInTheSlotOfOneWhoLeft()
{
    Configure();
    int alice = ConnectPlayer("Alice", 1);
    SPTest_DisconnectClient(alice);
    Respond(204);

    int bob = ConnectPlayer("Bob", 2);

    SPTest_AssertEquals(alice, bob, "Bob takes Alice's slot");
    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Bob", 2);
}

bool Fake_GetClientAuthIdUnvalidated(int client, AuthIdType authType, char[] auth, int maxlen, bool validate)
{
    if (validate)
    {
        return false;
    }

    return strcopy(auth, maxlen, "76561197960265729") > 0;
}

public void Test_LeavesOutTheIdUntilSteamValidatesThePlayer()
{
    Configure();
    SPTest_MockNative("GetClientAuthId", Fake_GetClientAuthIdUnvalidated);

    ConnectPlayer("Alice", 1);

    AssertBody(0, "{\"type\": \"player_joined\", \"payload\": {\"name\": \"Alice\"}}");
}

public void Test_EscapesQuotesInNames()
{
    Configure();

    ConnectPlayer("Al \"the pal\"", 1);

    AssertPlayerBody(0, "player_joined", "Al \\\"the pal\\\"", 1);
}

// ---------------------------------------------------------------------------------------------------------------------
// Leaves
public void Test_ReportsAPlayerLeaving()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ReportsTheNameFromTheDisconnectEvent()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice Renamed");

    AssertPlayerBody(1, "player_left", "Alice Renamed", 1);
}

public void Test_KeepsTheJoinNameWhenTheDisconnectEventHasNone()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "");

    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ReportsWhyAPlayerLeft()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice", "Disconnect by user.");

    AssertBody(1, "{\"type\": \"player_left\", \"payload\": {\"name\": \"Alice\", \"id\": \"76561197960265729\", \"reason\": \"Disconnect by user.\"}}");
}

public void Test_TrimsTheReasonAPlayerLeft()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice", "timed out\n");

    AssertBodyContains(1, "\"reason\": \"timed out\"}");
}

public void Test_LeavesOutABlankReason()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    FirePlayerDisconnect(GetClientUserId(client), "Alice", "   ");

    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ReportsALeaveOnlyOnce()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    int userId = GetClientUserId(client);
    Respond(204);

    FirePlayerDisconnect(userId, "Alice");
    Respond(204);
    FirePlayerDisconnect(userId, "Alice");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
}

public void Test_IgnoresTheLeaveOfAPlayerWhoseJoinWasNotReported()
{
    Configure();

    FirePlayerDisconnect(42, "Stranger");

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

public void Test_ReportsTheLeaveOfAPlayerWhoLeftDuringAMapChange()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    int userId = GetClientUserId(client);
    Respond(204);

    // During a map change the client disconnects without the game event, which follows when the player is gone for
    // good.
    SPTest_DisconnectClient(client);
    SPTest_StartMap("ctf_2fort");
    FirePlayerDisconnect(userId, "Alice");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_left", "Alice", 1);
}

public void Test_ForgetsAPlayerAfterTheirLeave()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    FirePlayerDisconnect(GetClientUserId(client), "Alice");

    SPTest_AssertEquals(0, g_iUserId[client], "userid of the slot");
    SPTest_AssertStrEquals("", g_sName[client], "name of the slot");
    SPTest_AssertStrEquals("", g_sId[client], "id of the slot");
}

// ---------------------------------------------------------------------------------------------------------------------
// Chat
public void Test_ReportsChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    Say(client, "hello there");

    AssertBody(1, "{\"type\": \"chat_message\", \"payload\": {\"name\": \"Alice\", \"id\": \"76561197960265729\", \"message\": \"hello there\", \"team_only\": false}}");
}

public void Test_ReportsTeamChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    OnClientSayCommand_Post(client, "say_team", "push left");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertBodyContains(1, "\"message\": \"push left\", \"team_only\": true}");
}

public void Test_TrimsChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    Say(client, "   hello  \n");

    AssertBodyContains(1, "\"message\": \"hello\",");
}

public void Test_IgnoresBlankChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    Say(client, "");
    Say(client, "    ");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_ReportsChatInTheCurrentName()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    SetClientName(client, "Alicia");
    Say(client, "new name");

    AssertBodyContains(1, "\"name\": \"Alicia\"");
}

public void Test_IgnoresChatFromTheServerConsole()
{
    Configure();

    Say(0, "server message");

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

public void Test_IgnoresChatFromAPlayerWhoseJoinWasNotReported()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    // Alice's slot, taken by a player the plugin has not seen yet.
    g_iUserId[client] = GetClientUserId(client) + 100;
    Say(client, "hello");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_IgnoresSilentChatTriggers()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    SPTest_StubNative("IsChatTrigger", true);

    Say(client, "/rtv");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_ReportsPublicChatTriggers()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    SPTest_StubNative("IsChatTrigger", true);

    Say(client, "!rtv");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
}

public void Test_ReportsChatStartingWithASlashThatIsNoTrigger()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    SPTest_StubNative("IsChatTrigger", false);

    Say(client, "/shrug");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
}

public void Test_EscapesChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    Say(client, "say \"hi\" \\o/");

    AssertBodyContains(1, "\"message\": \"say \\\"hi\\\" \\\\o/\"");
}

// ---------------------------------------------------------------------------------------------------------------------
// Reload
public void Test_RemembersThePlayersInGameOnAReloadWithoutReportingThem()
{
    int client = ConnectPlayer("Alice", 1);
    int bot    = SPTest_ConnectClient("Bot", ClientKind_Bot);

    // A reload: the plugin starts again with fresh globals and the players already in game.
    for (int slot = 1; slot <= MaxClients; slot++)
    {
        Nodex_ForgetPlayer(slot);
    }
    OnPluginStart();
    Configure();

    SPTest_AssertEquals(GetClientUserId(client), g_iUserId[client], "Alice is remembered");
    SPTest_AssertEquals(0, g_iUserId[bot], "the bot is not");
    SPTest_AssertEquals(0, RIPExtFake_RequestCount(), "no join is reported");

    FirePlayerDisconnect(GetClientUserId(client), "Alice");
    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
    AssertPlayerBody(0, "player_left", "Alice", 1);
}

// ---------------------------------------------------------------------------------------------------------------------
// Configuration
public void Test_SendsNothingWithoutAUrl()
{
    SPTest_SetConVar("sm_nodex_token", TEST_TOKEN);

    ConnectPlayer("Alice", 1);

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
    SPTest_AssertOutputContains("L [ERROR] sm_nodex_url or sm_nodex_token is empty, nothing is sent to the agent");
}

public void Test_SendsNothingWithoutAToken()
{
    SPTest_SetConVar("sm_nodex_url", TEST_URL);

    ConnectPlayer("Alice", 1);

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
    SPTest_AssertOutputContains("L [ERROR] sm_nodex_url or sm_nodex_token is empty");
}

public void Test_WarnsAboutAMissingConfigurationOncePerMap()
{
    SPTest_SpyNative("LogError");

    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);
    SPTest_AssertNativeCalled("LogError", 1);

    SPTest_StartMap("ctf_2fort");
    ConnectPlayer("Carol", 3);
    SPTest_AssertNativeCalled("LogError", 2);
}

public void Test_DoesNotReportAJoinMadeBeforeTheConfigurationLater()
{
    ConnectPlayer("Alice", 1);

    Configure();
    SPTest_StartMap("ctf_2fort");

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
}

public void Test_SendsWhatWaitedOnceTheConfigurationIsBack()
{
    Configure();
    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);

    SPTest_SetConVar("sm_nodex_url", "");
    Respond(204);
    SPTest_AssertEquals(1, RIPExtFake_RequestCount(), "nothing is sent without a url");

    SPTest_SetConVar("sm_nodex_url", TEST_URL);
    SPTest_StartMap("ctf_2fort");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Bob", 2);
}

// ---------------------------------------------------------------------------------------------------------------------
// Outbox
public void Test_SendsOneRequestAtATimeInOrder()
{
    Configure();
    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);
    ConnectPlayer("Carol", 3);

    SPTest_AssertEquals(1, RIPExtFake_RequestCount(), "before an answer");

    Respond(204);
    SPTest_AssertEquals(2, RIPExtFake_RequestCount(), "after one answer");
    AssertPlayerBody(1, "player_joined", "Bob", 2);

    Respond(204);
    SPTest_AssertEquals(3, RIPExtFake_RequestCount(), "after two answers");
    AssertPlayerBody(2, "player_joined", "Carol", 3);

    Respond(204);
    SPTest_AssertEquals(0, g_hQueue.Length, "queue");
    SPTest_Assert(!g_bSending, "nothing is in flight");
}

public void Test_TakesAny2xxAsTaken()
{
    Configure();
    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);
    SPTest_SpyNative("LogError");

    Respond(200);

    SPTest_AssertNativeNotCalled("LogError");
    AssertPlayerBody(1, "player_joined", "Bob", 2);
}

public void Test_RetriesWhenTheAgentDoesNotAnswer()
{
    Configure();
    ConnectPlayer("Alice", 1);

    Respond(0, "Connection refused");

    SPTest_AssertOutputContains("L [ERROR] could not reach the agent with the player_joined event, retrying: Connection refused");
    SPTest_AssertEquals(1, RIPExtFake_RequestCount(), "no retry before the wait");

    SPTest_Advance(1.1);

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Alice", 1);
}

public void Test_RetriesWhenThrottled()
{
    Configure();
    ConnectPlayer("Alice", 1);

    Respond(429);
    SPTest_Advance(1.1);

    SPTest_AssertOutputContains("L [ERROR] the agent could not take the player_joined event (HTTP 429), retrying");
    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Alice", 1);
}

public void Test_RetriesOnServerErrors()
{
    int statuses[] = { 500, 502, 503, 504 };
    Configure();
    ConnectPlayer("Alice", 1);

    for (int i = 0; i < sizeof(statuses); i++)
    {
        Respond(statuses[i]);
        SPTest_Advance(float(NODEX_MAX_RETRY_SECONDS) + 0.1);
        SPTest_AssertEquals(i + 2, RIPExtFake_RequestCount(), "after HTTP %d", statuses[i]);
        AssertPlayerBody(i + 1, "player_joined", "Alice", 1);
    }
}

public void Test_BacksOffDoublingUpToThirtySeconds()
{
    int waits[] = { 1, 2, 4, 8, 16, 30, 30 };
    Configure();
    ConnectPlayer("Alice", 1);

    for (int i = 0; i < sizeof(waits); i++)
    {
        Respond(503);

        SPTest_Advance(float(waits[i]) - 0.2);
        SPTest_AssertEquals(i + 1, RIPExtFake_RequestCount(), "just before retry %d after %d s", i + 1, waits[i]);

        SPTest_Advance(0.3);
        SPTest_AssertEquals(i + 2, RIPExtFake_RequestCount(), "just after retry %d after %d s", i + 1, waits[i]);
    }
}

public void Test_LogsAFailingRequestOnlyOnce()
{
    Configure();
    ConnectPlayer("Alice", 1);
    SPTest_SpyNative("LogError");

    for (int i = 0; i < 4; i++)
    {
        Respond(503);
        SPTest_Advance(float(NODEX_MAX_RETRY_SECONDS) + 0.1);
    }

    SPTest_AssertNativeCalled("LogError", 1);
}

public void Test_StartsTheBackoffOverAfterASuccess()
{
    Configure();
    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);

    Respond(503);
    SPTest_Advance(1.1);
    Respond(503);
    SPTest_Advance(2.1);
    Respond(204);
    SPTest_AssertEquals(4, RIPExtFake_RequestCount(), "Bob is sent");

    Respond(503);
    SPTest_Advance(1.1);

    SPTest_AssertEquals(5, RIPExtFake_RequestCount(), "Bob is retried after one second");
    AssertPlayerBody(4, "player_joined", "Bob", 2);
}

public void Test_HoldsBackLaterRequestsWhileRetrying()
{
    Configure();
    ConnectPlayer("Alice", 1);
    Respond(503);

    ConnectPlayer("Bob", 2);
    SPTest_AssertEquals(1, RIPExtFake_RequestCount(), "Bob waits for Alice");

    SPTest_Advance(1.1);
    AssertPlayerBody(1, "player_joined", "Alice", 1);
    Respond(204);

    SPTest_AssertEquals(3, RIPExtFake_RequestCount());
    AssertPlayerBody(2, "player_joined", "Bob", 2);
}

public void Test_KeepsRetryingAcrossAMapChange()
{
    Configure();
    ConnectPlayer("Alice", 1);
    Respond(503);

    SPTest_StartMap("ctf_2fort");
    SPTest_Advance(1.1);

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Alice", 1);
}

public void Test_DoesNotSendTwiceWhenTheMapChangesDuringARequest()
{
    Configure();
    ConnectPlayer("Alice", 1);

    SPTest_StartMap("ctf_2fort");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_DoesNotSendTwiceWhenTheMapChangesDuringARetryWait()
{
    Configure();
    ConnectPlayer("Alice", 1);
    Respond(503);

    SPTest_StartMap("ctf_2fort");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount(), "before the retry");
    SPTest_Advance(1.1);
    SPTest_AssertEquals(2, RIPExtFake_RequestCount(), "after the retry");
}

public void Test_DropsARequestTheAgentRefuses()
{
    int statuses[] = { 400, 401, 403, 404, 422 };
    Configure();

    for (int i = 0; i < sizeof(statuses); i++)
    {
        char name[16];
        FormatEx(name, sizeof(name), "Player%d", i);
        ConnectPlayer(name, i + 1);

        Respond(statuses[i]);

        char log[128];
        FormatEx(log, sizeof(log), "L [ERROR] the agent refused the player_joined event (HTTP %d), dropped it", statuses[i]);
        SPTest_AssertOutputContains(log);
        SPTest_AssertEquals(0, g_hQueue.Length, "queue after HTTP %d", statuses[i]);
        SPTest_Assert(!g_bSending, "nothing in flight after HTTP %d", statuses[i]);
    }

    SPTest_Advance(float(NODEX_MAX_RETRY_SECONDS) + 1.0);
    SPTest_AssertEquals(sizeof(statuses), RIPExtFake_RequestCount(), "nothing is retried");
}

public void Test_DropsAnAnswerThatIsNeitherASuccessNorRetryable()
{
    Configure();
    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);

    Respond(302);

    SPTest_AssertOutputContains("L [ERROR] the agent refused the player_joined event (HTTP 302), dropped it");
    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Bob", 2);
}

public void Test_SendsTheNextRequestAfterARefusedOne()
{
    Configure();
    ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);

    Respond(422);

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertPlayerBody(1, "player_joined", "Bob", 2);
}

public void Test_DropsRequestsBeyondTheQueueLimit()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);

    // The join is in flight; chat fills the rest of the queue.
    for (int i = 1; i < NODEX_MAX_QUEUED_REQUESTS; i++)
    {
        Say(client, "spam");
    }
    SPTest_AssertEquals(NODEX_MAX_QUEUED_REQUESTS, g_hQueue.Length, "queue when full");

    Say(client, "one too many");

    SPTest_AssertEquals(NODEX_MAX_QUEUED_REQUESTS, g_hQueue.Length, "queue after one more");
    SPTest_AssertOutputContains("L [ERROR] 256 requests wait for the agent already, dropped the chat_message event");

    Respond(204);
    Say(client, "room again");
    SPTest_AssertEquals(NODEX_MAX_QUEUED_REQUESTS, g_hQueue.Length, "queue after one was sent");
}
