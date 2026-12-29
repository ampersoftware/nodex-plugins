// Copyright (c) 2026 Amper Software S.R.L.

// The outbox: configuration, order, retries and what the agent refuses.

#include "../nodex.sp"
#include "testing.sp"

int  g_iTimeoutSet;

// The fake does not record a request's timeout, so the test catches what the plugin sets.
void Fake_HTTPRequestTimeoutSet(HTTPRequest request, int timeout)
{
    g_iTimeoutSet = timeout;
}

public void Test_CreatesItsConVars()
{
    SPTest_AssertConVar("sm_nodex_url", "");
    SPTest_AssertConVar("sm_nodex_token", "");
    SPTest_AssertConVar("sm_nodex_debug", "0");
    SPTest_AssertConVar("sm_nodex_version", PLUGIN_VERSION);
}

public void Test_SendsNothingWithoutPlayers()
{
    Configure();
    SPTest_Advance(5.0);

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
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
    SPTest_AssertOutputContains("L [ERROR] sm_nodex_url or sm_nodex_token is empty");
    SPTest_SpyNative("LogError");

    ConnectPlayer("Alice", 1);
    SPTest_AssertNativeNotCalled("LogError");

    SPTest_StartMap("ctf_2fort");
    ConnectPlayer("Bob", 2);
    ConnectPlayer("Carol", 3);
    SPTest_AssertNativeCalled("LogError", 1);
}

public void Test_DoesNotReportAJoinMadeBeforeTheConfigurationLater()
{
    ConnectPlayer("Alice", 1);

    Configure();
    SPTest_StartMap("ctf_2fort");
    Drain();

    SPTest_AssertEquals(0, CountEvents("player_joined"));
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

public void Test_LogsARefusedKindOfEventOnceAMap()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    SPTest_SpyNative("LogError");

    Say(client, "one");
    Respond(422);
    Say(client, "two");
    Respond(422);
    SPTest_AssertNativeCalled("LogError", 1);

    SPTest_StartMap("ctf_2fort");
    Drain();
    Say(client, "three");
    Respond(422);
    SPTest_AssertNativeCalled("LogError", 2);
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

public void Test_PrintsNoRequestsByDefault()
{
    Configure();
    SPTest_SpyNative("PrintToServer");

    ConnectPlayer("Alice", 1);
    Respond(204);

    SPTest_AssertNativeNotCalled("PrintToServer");
}

public void Test_PrintsEventsAndTheirAnswersWhenDebugging()
{
    Configure();
    SPTest_SetConVar("sm_nodex_debug", "1");

    ConnectPlayer("Alice", 1);
    SPTest_AssertOutputContains("[Nodex] POST /v1/events");
    SPTest_AssertOutputContains("\"type\": \"player_joined\"");

    Respond(0, "Connection refused");
    SPTest_AssertOutputContains("[Nodex] no answer to the player_joined event: Connection refused");

    SPTest_Advance(1.1);
    Respond(204);
    SPTest_AssertOutputContains("[Nodex] HTTP 204 for the player_joined event");
}

public void Test_PrintsEventsItCannotSendWhenDebugging()
{
    SPTest_SetConVar("sm_nodex_debug", "1");

    ConnectPlayer("Alice", 1);

    SPTest_AssertEquals(0, RIPExtFake_RequestCount());
    SPTest_AssertOutputContains("[Nodex] not sent, no url or token: POST /v1/events");
    SPTest_AssertOutputContains("\"type\": \"player_joined\"");
}

public void Test_PrintsLongBodiesInSeveralLines()
{
    SPTest_SetConVar("sm_nodex_debug", "1");

    // Two bytes each after an odd start, so that one of them is where the first line ends.
    char value[1201];
    for (int i = 0; i < 1200; i += 2)
    {
        value[i]     = 0xC3;
        value[i + 1] = 0xA9;
    }

    JSONObject body = new JSONObject();
    body.SetString("k", value);
    SPTest_SpyNative("PrintToServer");
    Nodex_DebugRequest(NODEX_DEBUG_EVENTS, "POST", "/v1/events", body);
    delete body;

    SPTest_AssertNativeCalled("PrintToServer", 3);
    SPTest_AssertOutputContains("[Nodex]   \xC3\xA9");
}
