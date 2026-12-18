/**
 * A fake of the REST in Pawn extension for sptest.
 *
 * JSON objects are kept as their serialized members, so a test compares a request body as text. Requests are recorded
 * instead of sent: a test reads what the plugin sent with RipextFake_Request* and RipextFake_GetRequest.
 *
 * sptest does not run a Function value (Call_StartFunction is not modelled), so the fake cannot run a request's
 * callback itself. To answer the oldest unanswered request, a test takes its response from RipextFake_Answer and calls
 * the plugin's callback with it.
 *
 * Only the natives this repository's plugins use are faked. Others stay unbound, and calling one fails the test.
 */

#if defined _sptest_ripext_included
    #endinput
#endif
#define _sptest_ripext_included

#include <sptest>
#include <ripext>

#define RIPEXT_FAKE_MEMBER_LENGTH 4096
#define RIPEXT_FAKE_BODY_LENGTH   8192

enum struct RipextFakeRequest
{
    char url[512];
    char authorization[512];
    int  timeout;
    bool posted;
    bool answered;
    char body[RIPEXT_FAKE_BODY_LENGTH];
    any  value;
}

// Every HTTPRequest the plugin created, in order. An HTTPRequest is its index here, plus one.
static ArrayList  g_RipextFakeRequests;
static HTTPStatus g_RipextFakeStatus;

/**
 * Returns how many requests the plugin posted.
 */
stock int         RipextFake_RequestCount()
{
    int count = 0;
    for (int i = 0; i < g_RipextFakeRequests.Length; i++)
    {
        if (g_RipextFakeRequests.Get(i, RipextFakeRequest::posted))
        {
            count++;
        }
    }

    return count;
}

/**
 * Returns how many posted requests wait for an answer.
 */
stock int RipextFake_PendingCount()
{
    int count = 0;
    for (int i = 0; i < g_RipextFakeRequests.Length; i++)
    {
        if (g_RipextFakeRequests.Get(i, RipextFakeRequest::posted) && !g_RipextFakeRequests.Get(i, RipextFakeRequest::answered))
        {
            count++;
        }
    }

    return count;
}

/**
 * Reads the index-th posted request, oldest first. Fails the test if there is none.
 */
stock void RipextFake_GetRequest(int index, RipextFakeRequest request)
{
    int posted = 0;
    for (int i = 0; i < g_RipextFakeRequests.Length; i++)
    {
        g_RipextFakeRequests.GetArray(i, request);
        if (request.posted && posted++ == index)
        {
            return;
        }
    }

    SPTest_Fail("expected a posted request #%d, the plugin posted %d", index, posted);
}

/**
 * Asserts the body of the index-th posted request.
 */
stock void RipextFake_AssertBody(int index, const char[] expected)
{
    RipextFakeRequest request;
    RipextFake_GetRequest(index, request);
    SPTest_AssertStrEquals(expected, request.body, "body of request #%d", index);
}

/**
 * Answers the oldest posted request that has no answer with status (0 for no answer), and returns the response to pass
 * to the request's callback, with the value the plugin posted it with. Fails the test if none waits.
 */
stock HTTPResponse RipextFake_Answer(int status, any &value = 0)
{
    RipextFakeRequest request;
    for (int i = 0; i < g_RipextFakeRequests.Length; i++)
    {
        g_RipextFakeRequests.GetArray(i, request);
        if (!request.posted || request.answered)
        {
            continue;
        }

        g_RipextFakeRequests.Set(i, true, RipextFakeRequest::answered);
        g_RipextFakeStatus = view_as<HTTPStatus>(status);
        value              = request.value;

        return view_as<HTTPResponse>(i + 1);
    }

    SPTest_Fail("expected a request waiting for an answer, there is none");
    return view_as<HTTPResponse>(0);
}

/**
 * Writes the JSON text of obj, as the agent would receive it.
 */
stock void RipextFake_Serialize(JSON obj, char[] buffer, int maxlen)
{
    ArrayList members = view_as<ArrayList>(obj);
    strcopy(buffer, maxlen, "{");

    char member[RIPEXT_FAKE_MEMBER_LENGTH];
    for (int i = 0; i < members.Length; i++)
    {
        members.GetString(i, member, sizeof(member));
        if (i > 0)
        {
            StrCat(buffer, maxlen, ",");
        }
        StrCat(buffer, maxlen, member);
    }

    StrCat(buffer, maxlen, "}");
}

static void RipextFake_Quote(const char[] text, char[] buffer, int maxlen)
{
    int length       = 0;
    buffer[length++] = '"';

    for (int i = 0; text[i] != '\0' && length < maxlen - 3; i++)
    {
        switch (text[i])
        {
            case '"', '\\':
            {
                buffer[length++] = '\\';
                buffer[length++] = text[i];
            }
            case '\n':
            {
                buffer[length++] = '\\';
                buffer[length++] = 'n';
            }
            default:
            {
                buffer[length++] = text[i];
            }
        }
    }

    buffer[length++] = '"';
    buffer[length]   = '\0';
}

// Replaces the member key of obj, or adds it last, keeping the order a key was first set in.
static void RipextFake_SetMember(JSON obj, const char[] key, const char[] value)
{
    ArrayList members = view_as<ArrayList>(obj);

    char      prefix[256];
    RipextFake_Quote(key, prefix, sizeof(prefix));
    StrCat(prefix, sizeof(prefix), ":");

    char member[RIPEXT_FAKE_MEMBER_LENGTH];
    FormatEx(member, sizeof(member), "%s%s", prefix, value);

    char existing[RIPEXT_FAKE_MEMBER_LENGTH];
    for (int i = 0; i < members.Length; i++)
    {
        members.GetString(i, existing, sizeof(existing));
        if (StrContains(existing, prefix) == 0)
        {
            members.SetString(i, member);
            return;
        }
    }

    members.PushString(member);
}

static JSONObject RipextFake_JSONObject()
{
    return view_as<JSONObject>(new ArrayList(ByteCountToCells(RIPEXT_FAKE_MEMBER_LENGTH)));
}

static bool RipextFake_JSONObjectSetString(JSONObject obj, const char[] key, const char[] value)
{
    char quoted[RIPEXT_FAKE_MEMBER_LENGTH];
    RipextFake_Quote(value, quoted, sizeof(quoted));
    RipextFake_SetMember(obj, key, quoted);
    return true;
}

static bool RipextFake_JSONObjectSetBool(JSONObject obj, const char[] key, bool value)
{
    RipextFake_SetMember(obj, key, value ? "true" : "false");
    return true;
}

// The value is copied, as ripext keeps its own reference: the caller may delete it after.
static bool RipextFake_JSONObjectSet(JSONObject obj, const char[] key, JSON value)
{
    char text[RIPEXT_FAKE_MEMBER_LENGTH];
    RipextFake_Serialize(value, text, sizeof(text));
    RipextFake_SetMember(obj, key, text);
    return true;
}

static HTTPRequest RipextFake_HTTPRequest(const char[] url)
{
    RipextFakeRequest request;
    strcopy(request.url, sizeof(request.url), url);
    request.timeout = 30;
    g_RipextFakeRequests.PushArray(request);

    return view_as<HTTPRequest>(g_RipextFakeRequests.Length);
}

static void RipextFake_HTTPRequestSetHeader(HTTPRequest request, const char[] name, const char[] format, any...)
{
    if (!StrEqual(name, "Authorization", false))
    {
        return;
    }

    RipextFakeRequest stored;
    g_RipextFakeRequests.GetArray(view_as<int>(request) - 1, stored);
    VFormat(stored.authorization, sizeof(stored.authorization), format, 4);
    g_RipextFakeRequests.SetArray(view_as<int>(request) - 1, stored);
}

static void RipextFake_HTTPRequestTimeoutSet(HTTPRequest request, int timeout)
{
    g_RipextFakeRequests.Set(view_as<int>(request) - 1, timeout, RipextFakeRequest::timeout);
}

static void RipextFake_HTTPRequestPost(HTTPRequest request, JSON data, HTTPRequestCallback callback, any value)
{
    RipextFakeRequest stored;
    g_RipextFakeRequests.GetArray(view_as<int>(request) - 1, stored);

    if (stored.posted)
    {
        SPTest_Fail("the plugin posted an HTTPRequest twice, which ripext had freed after the first");
    }

    stored.posted = true;
    stored.value  = value;
    RipextFake_Serialize(data, stored.body, sizeof(stored.body));
    g_RipextFakeRequests.SetArray(view_as<int>(request) - 1, stored);
}

static HTTPStatus RipextFake_HTTPResponseStatus(HTTPResponse response)
{
    return g_RipextFakeStatus;
}

public void __sptest_setup_ripext()
{
    g_RipextFakeRequests = new ArrayList(sizeof(RipextFakeRequest));
    g_RipextFakeStatus   = HTTPStatus_Invalid;

    SPTest_MockNativeIfUsed("JSONObject.JSONObject", RipextFake_JSONObject);
    SPTest_MockNativeIfUsed("JSONObject.SetString", RipextFake_JSONObjectSetString);
    SPTest_MockNativeIfUsed("JSONObject.SetBool", RipextFake_JSONObjectSetBool);
    SPTest_MockNativeIfUsed("JSONObject.Set", RipextFake_JSONObjectSet);
    SPTest_MockNativeIfUsed("HTTPRequest.HTTPRequest", RipextFake_HTTPRequest);
    SPTest_MockNativeIfUsed("HTTPRequest.SetHeader", RipextFake_HTTPRequestSetHeader);
    SPTest_MockNativeIfUsed("HTTPRequest.Timeout.set", RipextFake_HTTPRequestTimeoutSet);
    SPTest_MockNativeIfUsed("HTTPRequest.Post", RipextFake_HTTPRequestPost);
    SPTest_MockNativeIfUsed("HTTPResponse.Status.get", RipextFake_HTTPResponseStatus);
    SPTest_AddLibrary("ripext");
}
