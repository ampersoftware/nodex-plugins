/**
 * sptest fake of the REST in Pawn extension (ripext.inc).
 *
 * Include it in a test file after the plugin. The real ripext.inc, with
 * ripext/json.inc and ripext/http.inc, must be on the include path (through
 * "includes" in sptest.json), since the plugin compiles against it:
 *
 *     #include "myplugin.sp"
 *     #include <sptest>
 *     #include <sptest/ripext>
 *
 * JSON works as in RIPExt: handles are real (delete works), a value reached
 * through several handles is shared, objects keep their keys in order,
 * ToString writes what jansson writes for the same flags, and FromString
 * reads what jansson reads, failing with its messages. Floats are 32-bit, so
 * one read from JSON is written back as that float: 0.1 reads as 0.1 and
 * writes as 0.10000000149011612, where jansson writes 0.10000000000000001.
 *
 * No request leaves the server. The plugin's requests are recorded and wait
 * for the test: RIPExtFake_Respond answers the oldest waiting request straight
 * away, running its callback, and a response set with RIPExtFake_SetResponse
 * answers every request it matches on the next frame (SPTest_Wait). Files
 * that requests download and upload, and that ToFile and FromFile write and
 * read, live in memory, set and read with RIPExtFake_SetFile and
 * RIPExtFake_GetFile. The "ripext" library exists.
 */

#if defined _sptest_ripext_included
    #endinput
#endif
#define _sptest_ripext_included

#include <sptest>
#include <ripext>

/* What a handle of the fake is, kept under "sptest_rip" in the StringMap behind it. */
#define SPTEST_RIP_JSON           1
#define SPTEST_RIP_KEYS           2
#define SPTEST_RIP_REQUEST        3
#define SPTEST_RIP_RESPONSE       4
#define SPTEST_RIP_CLIENT         5

/* jansson's value types. */
#define SPTEST_JSON_OBJECT        0
#define SPTEST_JSON_ARRAY         1
#define SPTEST_JSON_STRING        2
#define SPTEST_JSON_INTEGER       3
#define SPTEST_JSON_REAL          4
#define SPTEST_JSON_TRUE          5
#define SPTEST_JSON_FALSE         6
#define SPTEST_JSON_NULL          7

/* What a request sends and gets back. */
#define SPTEST_RIP_SEND_JSON      0 /**< Get, Post, Put, Patch, Delete: the response holds JSON. */
#define SPTEST_RIP_SEND_FORM      1 /**< PostForm. */
#define SPTEST_RIP_SEND_DOWNLOAD  2 /**< DownloadFile. */
#define SPTEST_RIP_SEND_UPLOAD    3 /**< UploadFile. */

/* Lexer tokens besides the characters {}[]:, which stand for themselves. */
#define SPTEST_JSON_TOKEN_INVALID -1
#define SPTEST_JSON_TOKEN_EOF     0
#define SPTEST_JSON_TOKEN_STRING  256
#define SPTEST_JSON_TOKEN_INTEGER 257
#define SPTEST_JSON_TOKEN_REAL    258
#define SPTEST_JSON_TOKEN_TRUE    259
#define SPTEST_JSON_TOKEN_FALSE   260
#define SPTEST_JSON_TOKEN_NULL    261

/** The longest header, query or form value (RIPExt allows 8192 bytes; the plugin's stack is small). */
#define SPTEST_RIP_MAX_VALUE      4096

static int       g_SptestRIPNextId;
static ArrayList g_SptestRIPRequests;  /* every request performed, oldest first */
static ArrayList g_SptestRIPWaiting;   /* the requests not answered yet, oldest first */
static ArrayList g_SptestRIPResponses; /* the responses RIPExtFake_SetResponse set */
static StringMap g_SptestRIPFiles;     /* path -> ArrayList of the file's bytes */
static bool      g_SptestRIPAnswerQueued;

/* The parser's state, as jansson's lexer keeps it. */
static ArrayList g_SptestRIPSource;
static int       g_SptestRIPCursor;
static int       g_SptestRIPLine;
static int       g_SptestRIPColumn;
static int       g_SptestRIPLastColumn;
static int       g_SptestRIPContinuation; /* continuation bytes left in the character being read */
static int       g_SptestRIPParseFlags;
static int       g_SptestRIPDepth;
static int       g_SptestRIPToken;
static ArrayList g_SptestRIPSaved;  /* bytes of the token being read */
static ArrayList g_SptestRIPString; /* value of a string token, digits of an integer token */
static float     g_SptestRIPReal;
static bool      g_SptestRIPStreamError;
static char      g_SptestRIPError[256];
static int       g_SptestRIPErrorLine;
static int       g_SptestRIPErrorColumn;

/* ---------------------------------------------------------- for tests -- */

/*
 * A request is named by its index, in the order the plugin performed them,
 * or by a negative number counting back from the last (-1). A URL given to
 * match requests matches a request's URL, or, when it has no query string
 * itself, the request's URL without its query string. A method of "" matches
 * any. Headers are given as lines of "Name: value".
 */

/**
 * Returns how many HTTP requests the plugin has performed.
 */
stock int        RIPExtFake_RequestCount()
{
    return g_SptestRIPRequests.Length;
}

/**
 * Returns how many of the plugin's requests still wait for a response.
 */
stock int RIPExtFake_WaitingCount()
{
    return g_SptestRIPWaiting.Length;
}

/**
 * Returns the index of the last request made with method (such as "GET") to
 * url, or -1 if there is none.
 */
stock int RIPExtFake_FindRequest(const char[] method, const char[] url)
{
    for (int i = g_SptestRIPRequests.Length - 1; i >= 0; i--)
    {
        if (SptestRIP_Matches(g_SptestRIPRequests.Get(i), method, url))
        {
            return i;
        }
    }
    return -1;
}

/**
 * Copies the method of a request: GET, POST, PUT, PATCH or DELETE.
 * DownloadFile is a GET, UploadFile a PUT and PostForm a POST.
 */
stock void RIPExtFake_GetRequestMethod(int request, char[] buffer, int maxlength)
{
    SptestRIP_Sent(request).GetString("method", buffer, maxlength);
}

/**
 * Copies the URL a request went to, with the query parameters it appended.
 */
stock void RIPExtFake_GetRequestURL(int request, char[] buffer, int maxlength)
{
    ArrayList url;
    SptestRIP_Sent(request).GetValue("url", url);
    SptestRIP_CopyText(url, buffer, maxlength);
}

/**
 * Copies the body a request sent: the JSON of Post, Put and Patch, encoded as
 * RIPExt encodes it (no flags), the form of PostForm, the file of UploadFile.
 *
 * @return              Bytes copied.
 */
stock int RIPExtFake_GetRequestBody(int request, char[] buffer, int maxlength)
{
    ArrayList body;
    SptestRIP_Sent(request).GetValue("body", body);
    return SptestRIP_CopyText(body, buffer, maxlength);
}

/**
 * Reads the JSON a request sent (Post, Put, Patch) into a new handle, which
 * the test deletes.
 */
stock JSON RIPExtFake_GetRequestData(int request)
{
    ArrayList body;
    SptestRIP_Sent(request).GetValue("body", body);
    StringMap node = SptestRIP_Parse(body, 0);
    if (node == null)
    {
        SPTest_Fail("RIPExt: request %d did not send JSON (%s)", request, g_SptestRIPError);
    }
    return view_as<JSON>(node);
}

/**
 * Copies a header a request sent, by name in any case: RIPExt's own Accept
 * and Content-Type, those the plugin set, and Authorization for SetBasicAuth.
 *
 * @return              Whether the request sent the header.
 */
stock bool RIPExtFake_GetRequestHeader(int request, const char[] name, char[] buffer, int maxlength)
{
    StringMap headers;
    SptestRIP_Sent(request).GetValue("headers", headers);
    char[] lower = new char[strlen(name) + 1];
    SptestRIP_Lowercase(name, lower);
    return headers.GetString(lower, buffer, maxlength);
}

/**
 * Fails the test unless the plugin made a request with method to url.
 */
stock void RIPExtFake_AssertRequested(const char[] method, const char[] url)
{
    char made[512];
    SptestRIP_DescribeRequests(made, sizeof(made));
    SPTest_Assert(RIPExtFake_FindRequest(method, url) != -1, "expected a request %s %s, the plugin made %s",
                  method, url, made);
}

/**
 * Fails the test if the plugin made a request with method to url.
 */
stock void RIPExtFake_AssertNotRequested(const char[] method, const char[] url)
{
    char made[512];
    SptestRIP_DescribeRequests(made, sizeof(made));
    SPTest_Assert(RIPExtFake_FindRequest(method, url) == -1, "expected no request %s %s, the plugin made %s",
                  method, url, made);
}

/**
 * Answers the oldest waiting request, running its callback now. The body is
 * what HTTPResponse.Data reads (or what DownloadFile writes), and headers what
 * HTTPResponse.GetHeader finds. Fails the test if no request is waiting.
 */
stock void RIPExtFake_Respond(HTTPStatus status, const char[] body = "", const char[] headers = "")
{
    if (g_SptestRIPWaiting.Length == 0)
    {
        SPTest_Fail("RIPExtFake_Respond: no request is waiting for a response");
        return;
    }
    ArrayList text   = SptestRIP_Text(body);
    StringMap parsed = SptestRIP_ParseHeaders(headers);
    SptestRIP_Answer(g_SptestRIPWaiting.Get(0), status, text, parsed, "");
    delete text;
    delete parsed;
}

/**
 * Fails the oldest waiting request as cURL would when it cannot reach the
 * server: its callback runs now with HTTPStatus_Invalid, no body and error.
 * Fails the test if no request is waiting.
 */
stock void RIPExtFake_RespondError(const char[] error)
{
    if (g_SptestRIPWaiting.Length == 0)
    {
        SPTest_Fail("RIPExtFake_RespondError: no request is waiting for a response");
        return;
    }
    ArrayList text   = new ArrayList();
    StringMap parsed = new StringMap();
    SptestRIP_Answer(g_SptestRIPWaiting.Get(0), HTTPStatus_Invalid, text, parsed, error);
    delete text;
    delete parsed;
}

/**
 * Answers every request with method to url, those waiting and those to come,
 * on the next frame, as RIPExt answers on a later frame. A later response for
 * the same requests takes over. Set it from BeforePluginStart() for requests
 * OnPluginStart makes.
 */
stock void RIPExtFake_SetResponse(const char[] method, const char[] url, HTTPStatus status, const char[] body = "",
                                  const char[] headers = "")
{
    StringMap response = new StringMap();
    response.SetString("method", method);
    response.SetString("url", url);
    response.SetValue("status", status);
    response.SetValue("body", SptestRIP_Text(body));
    response.SetValue("headers", SptestRIP_ParseHeaders(headers));
    g_SptestRIPResponses.Push(response);
    SptestRIP_QueueAnswers();
}

/**
 * Puts a file where UploadFile and FromFile read it, by the path the plugin
 * gives them.
 */
stock void RIPExtFake_SetFile(const char[] path, const char[] contents)
{
    SptestRIP_WriteFile(path, SptestRIP_Text(contents));
}

/**
 * Copies a file DownloadFile or ToFile wrote, by the path the plugin gave.
 *
 * @return              Whether there is such a file.
 */
stock bool RIPExtFake_GetFile(const char[] path, char[] buffer, int maxlength)
{
    ArrayList contents;
    if (!g_SptestRIPFiles.GetValue(path, contents))
    {
        return false;
    }
    SptestRIP_CopyText(contents, buffer, maxlength);
    return true;
}

/* ---------------------------------------------------------- internals -- */

/* Text is an ArrayList of bytes, so it can be longer than any buffer the small plugin stack holds. */

static ArrayList SptestRIP_Text(const char[] s)
{
    ArrayList text = new ArrayList();
    SptestRIP_Append(text, s);
    return text;
}

static void SptestRIP_Append(ArrayList text, const char[] s)
{
    for (int i = 0; s[i] != '\0'; i++)
    {
        text.Push(s[i] & 0xFF);
    }
}

static void SptestRIP_AppendText(ArrayList text, ArrayList other)
{
    for (int i = 0; i < other.Length; i++)
    {
        text.Push(other.Get(i));
    }
}

/** Copies text into buffer as StringToLocalUTF8 does: cut to maxlength - 1 bytes without splitting a character. */
static int SptestRIP_CopyText(ArrayList text, char[] buffer, int maxlength)
{
    if (maxlength <= 0)
    {
        return 0;
    }
    int length = text.Length;
    if (length > maxlength - 1)
    {
        length   = maxlength - 1;
        int lead = length - 1;
        while (lead > 0 && (text.Get(lead) & 0xC0) == 0x80)
        {
            lead--;
        }
        if (lead >= 0)
        {
            int first = text.Get(lead), size = 1;
            if (first >= 0xF0)
            {
                size = 4;
            }
            else if (first >= 0xE0)
            {
                size = 3;
            }
            else if (first >= 0xC0)
            {
                size = 2;
            }
            if (lead + size > length)
            {
                length = lead;
            }
        }
    }
    for (int i = 0; i < length; i++)
    {
        buffer[i] = text.Get(i);
    }
    buffer[length] = '\0';
    return length;
}

/** Compares two texts byte by byte, as strcmp does. */
static int SptestRIP_CompareText(ArrayList a, ArrayList b)
{
    int lengthA = a.Length, lengthB = b.Length;
    for (int i = 0; i < lengthA && i < lengthB; i++)
    {
        int difference = a.Get(i) - b.Get(i);
        if (difference != 0)
        {
            return difference;
        }
    }
    return lengthA - lengthB;
}

/** Decodes the UTF-8 character at pos into codepoint, returning its length, or 0 if it is not valid UTF-8. */
static int SptestRIP_DecodeUTF8(ArrayList text, int pos, int &codepoint)
{
    int first = text.Get(pos), size, minimum;
    if (first < 0x80)
    {
        codepoint = first;
        return 1;
    }
    if (first < 0xC2)
    {
        return 0;
    }
    if (first < 0xE0)
    {
        size      = 2;
        codepoint = first & 0x1F;
        minimum   = 0x80;
    }
    else if (first < 0xF0)
    {
        size      = 3;
        codepoint = first & 0x0F;
        minimum   = 0x800;
    }
    else if (first < 0xF5)
    {
        size      = 4;
        codepoint = first & 0x07;
        minimum   = 0x10000;
    }
    else
    {
        return 0;
    }
    if (pos + size > text.Length)
    {
        return 0;
    }
    for (int i = 1; i < size; i++)
    {
        int next = text.Get(pos + i);
        if ((next & 0xC0) != 0x80)
        {
            return 0;
        }
        codepoint = (codepoint << 6) | (next & 0x3F);
    }
    if (codepoint < minimum || codepoint > 0x10FFFF || (codepoint >= 0xD800 && codepoint <= 0xDFFF))
    {
        return 0;
    }
    return size;
}

static bool SptestRIP_IsUTF8(ArrayList text)
{
    int codepoint;
    for (int pos = 0; pos < text.Length;)
    {
        int size = SptestRIP_DecodeUTF8(text, pos, codepoint);
        if (size == 0)
        {
            return false;
        }
        pos += size;
    }
    return true;
}

static void SptestRIP_EncodeUTF8(ArrayList text, int codepoint)
{
    if (codepoint < 0x80)
    {
        text.Push(codepoint);
    }
    else if (codepoint < 0x800)
    {
        text.Push(0xC0 | (codepoint >> 6));
        text.Push(0x80 | (codepoint & 0x3F));
    }
    else if (codepoint < 0x10000)
    {
        text.Push(0xE0 | (codepoint >> 12));
        text.Push(0x80 | ((codepoint >> 6) & 0x3F));
        text.Push(0x80 | (codepoint & 0x3F));
    }
    else
    {
        text.Push(0xF0 | (codepoint >> 18));
        text.Push(0x80 | ((codepoint >> 12) & 0x3F));
        text.Push(0x80 | ((codepoint >> 6) & 0x3F));
        text.Push(0x80 | (codepoint & 0x3F));
    }
}

static bool SptestRIP_IsDigit(int c)
{
    return c >= '0' && c <= '9';
}

static bool SptestRIP_IsAlpha(int c)
{
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}

static bool SptestRIP_IsHex(int c)
{
    return SptestRIP_IsDigit(c) || (c >= 'A' && c <= 'F') || (c >= 'a' && c <= 'f');
}

/** Writes s lowercased into lower, which holds strlen(s) + 1 bytes. */
static void SptestRIP_Lowercase(const char[] s, char[] lower)
{
    int i;
    for (i = 0; s[i] != '\0'; i++)
    {
        lower[i] = (s[i] >= 'A' && s[i] <= 'Z') ? s[i] + 32 : s[i];
    }
    lower[i] = '\0';
}

/** Appends "\uXXXX" for a UTF-16 unit. */
static void SptestRIP_AppendEscape(ArrayList out, int unit)
{
    char hex[] = "0123456789ABCDEF";
    out.Push('\\');
    out.Push('u');
    for (int shift = 12; shift >= 0; shift -= 4)
    {
        out.Push(hex[(unit >> shift) & 0xF]);
    }
}

/** Appends "\uXXXX" for a UTF-16 unit to a string. */
static void SptestRIP_CatEscape(char[] buffer, int maxlength, int unit)
{
    char hex[] = "0123456789ABCDEF", escape[7] = "\\u";
    for (int i = 0; i < 4; i++)
    {
        escape[2 + i] = hex[(unit >> (12 - 4 * i)) & 0xF];
    }
    StrCat(buffer, maxlength, escape);
}

/* -------------------------------------------------------------- handles -- */

static StringMap SptestRIP_NewHandle(int kind)
{
    StringMap handle = new StringMap();
    handle.SetValue("sptest_rip", kind);
    return handle;
}

/** Returns the StringMap behind a handle of the fake, raising RIPExt's error for a handle that is not one. */
static StringMap SptestRIP_Read(Handle handle, int kind, const char[] what)
{
    if (handle == null)
    {
        ThrowError("Invalid %s handle %x (error %d)", what, handle, 4);
    }
    if (!IsValidHandle(handle))
    {
        ThrowError("Invalid %s handle %x (error %d)", what, handle, 3);
    }
    int actual;
    if (!view_as<StringMap>(handle).GetValue("sptest_rip", actual) || actual != kind)
    {
        ThrowError("Invalid %s handle %x (error %d)", what, handle, 2);
    }
    return view_as<StringMap>(handle);
}

static StringMap SptestRIP_Json(Handle handle)
{
    return SptestRIP_Read(handle, SPTEST_RIP_JSON, "JSON");
}

/* ----------------------------------------------------------- JSON values -- */

/*
 * A JSON value is a StringMap: its "type", an "id" telling values apart
 * whichever handle reaches them, a "value" cell (an integer's low 32 bits, a
 * real), "text" bytes (a string, an integer's digits) and, for arrays and
 * objects, "items": value handles, or for objects entries (StringMaps of a
 * "key" text and a "value" handle) indexed by key in "index". The handles a
 * value holds are its own: Get gives the plugin a clone of one.
 */

static StringMap SptestRIP_NewNode(int type)
{
    StringMap node = SptestRIP_NewHandle(SPTEST_RIP_JSON);
    node.SetValue("id", ++g_SptestRIPNextId);
    node.SetValue("type", type);
    if (type == SPTEST_JSON_OBJECT || type == SPTEST_JSON_ARRAY)
    {
        node.SetValue("items", new ArrayList());
    }
    if (type == SPTEST_JSON_OBJECT)
    {
        node.SetValue("index", new StringMap());
    }
    return node;
}

/** Makes a string value of text, which it takes; null when text is not UTF-8, as json_string. */
static StringMap SptestRIP_NewString(ArrayList text)
{
    if (!SptestRIP_IsUTF8(text))
    {
        delete text;
        return null;
    }
    StringMap node = SptestRIP_NewNode(SPTEST_JSON_STRING);
    node.SetValue("text", text);
    return node;
}

static StringMap SptestRIP_NewInteger(int value)
{
    char digits[12];
    IntToString(value, digits, sizeof(digits));
    return SptestRIP_NewIntegerText(SptestRIP_Text(digits));
}

/** Makes an integer of the text of a 64-bit integer (as SptestRIP_IntegerText leaves it), which it takes. */
static StringMap SptestRIP_NewIntegerText(ArrayList digits)
{
    StringMap node = SptestRIP_NewNode(SPTEST_JSON_INTEGER);
    node.SetValue("text", digits);
    int value, i = digits.Get(0) == '-' ? 1 : 0;
    for (int d = i; d < digits.Length; d++)
    {
        value = value * 10 + (digits.Get(d) - '0'); /* wraps to the low 32 bits */
    }
    node.SetValue("value", i == 1 ? -value : value);
    return node;
}

/** Makes an integer of value read as strtoll reads it: out of range clamps. */
static StringMap SptestRIP_NewInteger64(const char[] value)
{
    int i;
    while (value[i] == ' ' || (value[i] >= '\t' && value[i] <= '\r'))
    {
        i++;
    }
    bool negative;
    if (value[i] == '-' || value[i] == '+')
    {
        negative = value[i] == '-';
        i++;
    }
    ArrayList digits = new ArrayList();
    for (; SptestRIP_IsDigit(value[i]); i++)
    {
        digits.Push(value[i]);
    }
    if (!SptestRIP_IntegerText(digits, negative))
    {
        digits.Clear();
        if (negative)
        {
            SptestRIP_Append(digits, "-9223372036854775808");
        }
        else
        {
            SptestRIP_Append(digits, "9223372036854775807");
        }
    }
    return SptestRIP_NewIntegerText(digits);
}

/**
 * Turns decimal digits (without a sign) into a 64-bit integer's text: leading
 * zeros dropped, "-" in front when negative and not zero. Returns false when
 * the number does not fit in 64 bits.
 */
static bool SptestRIP_IntegerText(ArrayList digits, bool negative)
{
    while (digits.Length > 1 && digits.Get(0) == '0')
    {
        digits.Erase(0);
    }
    if (digits.Length == 0)
    {
        digits.Push('0');
    }
    if (digits.Length == 1 && digits.Get(0) == '0')
    {
        return true;
    }
    if (digits.Length > 19)
    {
        return false;
    }
    if (digits.Length == 19)
    {
        char limit[20] = "9223372036854775807";
        if (negative)
        {
            limit[18] = '8';
        }
        for (int i = 0; i < 19; i++)
        {
            int digit = digits.Get(i);
            if (digit != limit[i])
            {
                if (digit > limit[i])
                {
                    return false;
                }
                break;
            }
        }
    }
    if (negative)
    {
        digits.ShiftUp(0);
        digits.Set(0, '-');
    }
    return true;
}

/** Makes a real; null for NaN and infinity, which jansson refuses. */
static StringMap SptestRIP_NewReal(float value)
{
    if (((view_as<int>(value) >>> 23) & 0xFF) == 0xFF)
    {
        return null;
    }
    StringMap node = SptestRIP_NewNode(SPTEST_JSON_REAL);
    node.SetValue("value", value);
    return node;
}

static int SptestRIP_Type(StringMap node)
{
    int type;
    node.GetValue("type", type);
    return type;
}

static int SptestRIP_Id(StringMap node)
{
    int id;
    node.GetValue("id", id);
    return id;
}

static ArrayList SptestRIP_Items(StringMap node)
{
    ArrayList items;
    node.GetValue("items", items);
    return items;
}

static ArrayList SptestRIP_TextOf(StringMap node)
{
    ArrayList text;
    node.GetValue("text", text);
    return text;
}

/** json_integer_value: the low 32 bits of an integer, 0 for anything else. */
static int SptestRIP_IntValue(StringMap node)
{
    int value;
    if (SptestRIP_Type(node) == SPTEST_JSON_INTEGER)
    {
        node.GetValue("value", value);
    }
    return value;
}

/** json_number_value as a float: integers and reals, 0.0 for anything else. */
static float SptestRIP_NumberValue(StringMap node)
{
    float value;
    switch (SptestRIP_Type(node))
    {
        case SPTEST_JSON_REAL:
        {
            node.GetValue("value", value);
        }
        case SPTEST_JSON_INTEGER:
        {
            char digits[24];
            SptestRIP_CopyText(SptestRIP_TextOf(node), digits, sizeof(digits));
            value = StringToFloat(digits);
        }
    }
    return value;
}

static void SptestRIP_Int64Value(StringMap node, char[] buffer, int maxlength)
{
    if (SptestRIP_Type(node) == SPTEST_JSON_INTEGER)
    {
        SptestRIP_CopyText(SptestRIP_TextOf(node), buffer, maxlength);
    }
    else
    {
        strcopy(buffer, maxlength, "0");
    }
}

static bool SptestRIP_StringValue(StringMap node, char[] buffer, int maxlength)
{
    if (SptestRIP_Type(node) != SPTEST_JSON_STRING)
    {
        return false;
    }
    SptestRIP_CopyText(SptestRIP_TextOf(node), buffer, maxlength);
    return true;
}

/* ------------------------------------------------------------- objects -- */

static StringMap SptestRIP_Entry(StringMap obj, const char[] key)
{
    if (SptestRIP_Type(obj) != SPTEST_JSON_OBJECT)
    {
        return null;
    }
    StringMap index, entry;
    obj.GetValue("index", index);
    if (!index.GetValue(key, entry))
    {
        return null;
    }
    return entry;
}

/** json_object_get: the object's value at key, or null. */
static StringMap SptestRIP_ObjectGet(StringMap obj, const char[] key)
{
    StringMap entry = SptestRIP_Entry(obj, key), value;
    if (entry == null)
    {
        return null;
    }
    entry.GetValue("value", value);
    return value;
}

static bool SptestRIP_HasKeyText(StringMap obj, ArrayList key)
{
    char[] name = new char[key.Length + 1];
    SptestRIP_CopyText(key, name, key.Length + 1);
    return SptestRIP_Entry(obj, name) != null;
}

static bool SptestRIP_ObjectSet(StringMap obj, const char[] key, StringMap value)
{
    return SptestRIP_ObjectSetText(obj, SptestRIP_Text(key), value);
}

/**
 * json_object_set_new: sets key (a text it takes) to value (a handle it
 * takes), keeping the place of a key already there. Fails, closing value, on
 * a value that is not an obj, a key that is not UTF-8 or the obj itself.
 */
static bool SptestRIP_ObjectSetText(StringMap obj, ArrayList key, StringMap value)
{
    if (value == null)
    {
        delete key;
        return false;
    }
    if (SptestRIP_Type(obj) != SPTEST_JSON_OBJECT || SptestRIP_Id(obj) == SptestRIP_Id(value)
        || !SptestRIP_IsUTF8(key))
    {
        delete key;
        delete value;
        return false;
    }
    char[] name = new char[key.Length + 1];
    SptestRIP_CopyText(key, name, key.Length + 1);
    StringMap entry = SptestRIP_Entry(obj, name);
    if (entry != null)
    {
        delete key;
        StringMap old;
        entry.GetValue("value", old);
        delete old;
        entry.SetValue("value", value);
        return true;
    }
    entry = new StringMap();
    entry.SetValue("key", key);
    entry.SetValue("value", value);
    SptestRIP_Items(obj).Push(entry);
    StringMap index;
    obj.GetValue("index", index);
    index.SetValue(name, entry);
    return true;
}

static void SptestRIP_DeleteEntry(StringMap entry)
{
    ArrayList key;
    StringMap value;
    entry.GetValue("key", key);
    entry.GetValue("value", value);
    delete key;
    delete value;
    delete entry;
}

static bool SptestRIP_ObjectRemove(StringMap obj, const char[] key)
{
    StringMap entry = SptestRIP_Entry(obj, key);
    if (entry == null)
    {
        return false;
    }
    StringMap index;
    obj.GetValue("index", index);
    index.Remove(key);
    ArrayList items = SptestRIP_Items(obj);
    items.Erase(items.FindValue(entry));
    SptestRIP_DeleteEntry(entry);
    return true;
}

static bool SptestRIP_ObjectClear(StringMap obj)
{
    if (SptestRIP_Type(obj) != SPTEST_JSON_OBJECT)
    {
        return false;
    }
    ArrayList items = SptestRIP_Items(obj);
    for (int i = 0; i < items.Length; i++)
    {
        SptestRIP_DeleteEntry(items.Get(i));
    }
    items.Clear();
    StringMap index;
    obj.GetValue("index", index);
    index.Clear();
    return true;
}

/* -------------------------------------------------------------- arrays -- */

static StringMap SptestRIP_ArrayGet(StringMap array, int index)
{
    if (SptestRIP_Type(array) != SPTEST_JSON_ARRAY)
    {
        return null;
    }
    ArrayList items = SptestRIP_Items(array);
    if (index < 0 || index >= items.Length)
    {
        return null;
    }
    return items.Get(index);
}

/** json_array_set_new: replaces the value at index with value (a handle it takes). */
static bool SptestRIP_ArraySet(StringMap array, int index, StringMap value)
{
    if (value == null)
    {
        return false;
    }
    if (SptestRIP_ArrayGet(array, index) == null || SptestRIP_Id(array) == SptestRIP_Id(value))
    {
        delete value;
        return false;
    }
    ArrayList items = SptestRIP_Items(array);
    StringMap old   = items.Get(index);
    delete old;
    items.Set(index, value);
    return true;
}

/** json_array_append_new: appends value (a handle it takes). */
static bool SptestRIP_ArrayAppend(StringMap array, StringMap value)
{
    if (value == null)
    {
        return false;
    }
    if (SptestRIP_Type(array) != SPTEST_JSON_ARRAY || SptestRIP_Id(array) == SptestRIP_Id(value))
    {
        delete value;
        return false;
    }
    SptestRIP_Items(array).Push(value);
    return true;
}

static bool SptestRIP_ArrayRemove(StringMap array, int index)
{
    StringMap value = SptestRIP_ArrayGet(array, index);
    if (value == null)
    {
        return false;
    }
    delete value;
    SptestRIP_Items(array).Erase(index);
    return true;
}

static bool SptestRIP_ArrayClear(StringMap array)
{
    if (SptestRIP_Type(array) != SPTEST_JSON_ARRAY)
    {
        return false;
    }
    ArrayList items = SptestRIP_Items(array);
    for (int i = 0; i < items.Length; i++)
    {
        StringMap value = items.Get(i);
        delete value;
    }
    items.Clear();
    return true;
}

/* ------------------------------------------------------------ encoding -- */

/** Encodes node as json_dumps does with flags, or returns null where json_dumps fails. */
static ArrayList SptestRIP_Dump(StringMap node, int flags)
{
    int type = SptestRIP_Type(node);
    if (!(flags & JSON_ENCODE_ANY) && type != SPTEST_JSON_OBJECT && type != SPTEST_JSON_ARRAY)
    {
        return null;
    }
    ArrayList out = new ArrayList(), parents = new ArrayList();
    bool      ok = SptestRIP_DumpValue(node, flags, 0, parents, out);
    delete parents;
    if (!ok)
    {
        delete out;
        return null;
    }
    return out;
}

static bool SptestRIP_DumpValue(StringMap node, int flags, int depth, ArrayList parents, ArrayList out)
{
    bool embed = (flags & JSON_EMBED) != 0;
    flags &= ~JSON_EMBED;
    switch (SptestRIP_Type(node))
    {
        case SPTEST_JSON_NULL:
        {
            SptestRIP_Append(out, "null");
        }
        case SPTEST_JSON_TRUE:
        {
            SptestRIP_Append(out, "true");
        }
        case SPTEST_JSON_FALSE:
        {
            SptestRIP_Append(out, "false");
        }
        case SPTEST_JSON_INTEGER:
        {
            SptestRIP_AppendText(out, SptestRIP_TextOf(node));
        }
        case SPTEST_JSON_REAL:
        {
            float value;
            node.GetValue("value", value);
            SptestRIP_DumpReal(value, (flags >> 11) & 0x1F, out);
        }
        case SPTEST_JSON_STRING:
        {
            return SptestRIP_DumpString(SptestRIP_TextOf(node), flags, out);
        }
        default:
        {
            return SptestRIP_DumpContainer(node, flags, depth, embed, parents, out);
        }
    }
    return true;
}

static bool SptestRIP_DumpContainer(StringMap node, int flags, int depth, bool embed, ArrayList parents, ArrayList out)
{
    bool obj = SptestRIP_Type(node) == SPTEST_JSON_OBJECT;
    int  id  = SptestRIP_Id(node);
    if (parents.FindValue(id) != -1)
    {
        return false; /* a value inside itself */
    }
    ArrayList items = SptestRIP_Items(node);
    int       count = items.Length;
    if (!embed)
    {
        out.Push(obj ? '{' : '[');
    }
    if (count == 0)
    {
        if (!embed)
        {
            out.Push(obj ? '}' : ']');
        }
        return true;
    }
    parents.Push(id);
    ArrayList order = items;
    if (obj && (flags & JSON_SORT_KEYS))
    {
        order = SptestRIP_SortedEntries(items);
    }
    SptestRIP_Indent(flags, depth + 1, false, out);
    bool ok = true;
    for (int i = 0; i < count && ok; i++)
    {
        StringMap value = order.Get(i);
        if (obj)
        {
            StringMap entry = value;
            ArrayList key;
            entry.GetValue("key", key);
            entry.GetValue("value", value);
            ok = SptestRIP_DumpString(key, flags, out);
            out.Push(':');
            if (!(flags & JSON_COMPACT))
            {
                out.Push(' ');
            }
        }
        ok = ok && SptestRIP_DumpValue(value, flags, depth + 1, parents, out);
        if (i < count - 1)
        {
            out.Push(',');
            SptestRIP_Indent(flags, depth + 1, true, out);
        }
        else
        {
            SptestRIP_Indent(flags, depth, false, out);
        }
    }
    if (order != items)
    {
        delete order;
    }
    parents.Erase(parents.Length - 1);
    if (!embed)
    {
        out.Push(obj ? '}' : ']');
    }
    return ok;
}

static ArrayList SptestRIP_SortedEntries(ArrayList entries)
{
    ArrayList sorted = entries.Clone();
    for (int i = 1; i < sorted.Length; i++)
    {
        StringMap entry = sorted.Get(i);
        int       j     = i - 1;
        while (j >= 0 && SptestRIP_CompareKeys(sorted.Get(j), entry) > 0)
        {
            sorted.Set(j + 1, sorted.Get(j));
            j--;
        }
        sorted.Set(j + 1, entry);
    }
    return sorted;
}

static int SptestRIP_CompareKeys(StringMap a, StringMap b)
{
    ArrayList keyA, keyB;
    a.GetValue("key", keyA);
    b.GetValue("key", keyB);
    return SptestRIP_CompareText(keyA, keyB);
}

static void SptestRIP_Indent(int flags, int depth, bool space, ArrayList out)
{
    int width = flags & 0x1F;
    if (width > 0)
    {
        out.Push('\n');
        for (int i = depth * width; i > 0; i--)
        {
            out.Push(' ');
        }
    }
    else if (space && !(flags & JSON_COMPACT))
    {
        out.Push(' ');
    }
}

static bool SptestRIP_DumpString(ArrayList text, int flags, ArrayList out)
{
    out.Push('"');
    int length = text.Length, codepoint;
    for (int pos = 0; pos < length;)
    {
        int size = SptestRIP_DecodeUTF8(text, pos, codepoint);
        if (size == 0)
        {
            return false;
        }
        bool escape = codepoint == '\\' || codepoint == '"' || codepoint < 0x20
                   || ((flags & JSON_ESCAPE_SLASH) && codepoint == '/') || ((flags & JSON_ENSURE_ASCII) && codepoint > 0x7F);
        if (!escape)
        {
            for (int i = 0; i < size; i++)
            {
                out.Push(text.Get(pos + i));
            }
        }
        else
        {
            switch (codepoint)
            {
                case '\\':
                {
                    SptestRIP_Append(out, "\\\\");
                }
                case '"':
                {
                    SptestRIP_Append(out, "\\\"");
                }
                case 8:
                {
                    SptestRIP_Append(out, "\\b");
                }
                case 12:
                {
                    SptestRIP_Append(out, "\\f");
                }
                case 10:
                {
                    SptestRIP_Append(out, "\\n");
                }
                case 13:
                {
                    SptestRIP_Append(out, "\\r");
                }
                case 9:
                {
                    SptestRIP_Append(out, "\\t");
                }
                case '/':
                {
                    SptestRIP_Append(out, "\\/");
                }
                default:
                {
                    if (codepoint < 0x10000)
                    {
                        SptestRIP_AppendEscape(out, codepoint);
                    }
                    else
                    {
                        int offset = codepoint - 0x10000;
                        SptestRIP_AppendEscape(out, 0xD800 | ((offset & 0xFFC00) >> 10));
                        SptestRIP_AppendEscape(out, 0xDC00 | (offset & 0x3FF));
                    }
                }
            }
        }
        pos += size;
    }
    out.Push('"');
    return true;
}

/**
 * Writes value as jansson writes a real: printf's "%.17g" (or the precision
 * JSON_REAL_PRECISION gives) of the float's exact value, with ".0" added to a
 * whole number and the exponent's "+" and leading zeros dropped.
 */
static void SptestRIP_DumpReal(float value, int precision, ArrayList out)
{
    if (precision == 0)
    {
        precision = 17;
    }
    int bits = view_as<int>(value);
    if (bits < 0)
    {
        out.Push('-');
    }
    int exponent = (bits >>> 23) & 0xFF, mantissa = bits & 0x7FFFFF;
    if (exponent == 0 && mantissa == 0)
    {
        SptestRIP_Append(out, "0.0");
        return;
    }
    int shift;
    if (exponent == 0)
    {
        shift = -149;
    }
    else
    {
        mantissa |= 0x800000;
        shift = exponent - 150;
    }

    /* The exact value mantissa * 2^shift in decimal digits, least significant
       first: mantissa * 2^shift, or mantissa * 5^-shift with -shift digits after the point. */
    int digits[160], length, point;
    for (int m = mantissa; m > 0; m /= 10)
    {
        digits[length++] = m % 10;
    }
    int factor = shift >= 0 ? 2 : 5, times = shift >= 0 ? shift : -shift;
    if (shift < 0)
    {
        point = times;
    }
    for (int t = 0; t < times; t++)
    {
        int carry;
        for (int i = 0; i < length; i++)
        {
            int product = digits[i] * factor + carry;
            digits[i]   = product % 10;
            carry       = product / 10;
        }
        while (carry > 0)
        {
            digits[length++] = carry % 10;
            carry /= 10;
        }
    }
    int exp10 = length - 1 - point;

    /* Round to precision significant digits, half to even. */
    int significant[32];
    for (int i = 0; i < precision; i++)
    {
        significant[i] = i < length ? digits[length - 1 - i] : 0;
    }
    if (length > precision)
    {
        int  next = digits[length - 1 - precision];
        bool rest;
        for (int i = length - 2 - precision; i >= 0 && !rest; i--)
        {
            rest = digits[i] != 0;
        }
        if (next > 5 || (next == 5 && (rest || significant[precision - 1] % 2 == 1)))
        {
            int i = precision - 1;
            while (i >= 0 && significant[i] == 9)
            {
                significant[i--] = 0;
            }
            if (i >= 0)
            {
                significant[i]++;
            }
            else
            {
                significant[0] = 1;
                exp10++;
            }
        }
    }
    int count = precision;
    while (count > 1 && significant[count - 1] == 0)
    {
        count--;
    }

    if (exp10 < -4 || exp10 >= precision)
    {
        out.Push('0' + significant[0]);
        if (count > 1)
        {
            out.Push('.');
            for (int i = 1; i < count; i++)
            {
                out.Push('0' + significant[i]);
            }
        }
        out.Push('e');
        if (exp10 < 0)
        {
            out.Push('-');
            exp10 = -exp10;
        }
        char text[8];
        IntToString(exp10, text, sizeof(text));
        SptestRIP_Append(out, text);
    }
    else if (exp10 >= 0)
    {
        for (int i = 0; i <= exp10; i++)
        {
            out.Push('0' + (i < count ? significant[i] : 0));
        }
        out.Push('.');
        if (count > exp10 + 1)
        {
            for (int i = exp10 + 1; i < count; i++)
            {
                out.Push('0' + significant[i]);
            }
        }
        else
        {
            out.Push('0');
        }
    }
    else
    {
        out.Push('0');
        out.Push('.');
        for (int i = -1; i > exp10; i--)
        {
            out.Push('0');
        }
        for (int i = 0; i < count; i++)
        {
            out.Push('0' + significant[i]);
        }
    }
}

/* ------------------------------------------------------------ decoding -- */

/**
 * Decodes source as json_loads does with flags. Returns the value, or null
 * with the error in g_SptestRIPError, g_SptestRIPErrorLine and g_SptestRIPErrorColumn.
 */
static StringMap SptestRIP_Parse(ArrayList source, int flags)
{
    g_SptestRIPSource       = source;
    g_SptestRIPCursor       = 0;
    g_SptestRIPLine         = 1;
    g_SptestRIPColumn       = 0;
    g_SptestRIPLastColumn   = 0;
    g_SptestRIPContinuation = 0;
    g_SptestRIPParseFlags   = flags;
    g_SptestRIPDepth        = 0;
    g_SptestRIPStreamError  = false;
    g_SptestRIPError[0]     = '\0';
    g_SptestRIPSaved        = new ArrayList();
    g_SptestRIPString       = new ArrayList();
    StringMap result        = SptestRIP_ParseDocument();
    delete g_SptestRIPSaved;
    delete g_SptestRIPString;
    return result;
}

static StringMap SptestRIP_ParseDocument()
{
    SptestRIP_Scan();
    if (!(g_SptestRIPParseFlags & JSON_DECODE_ANY) && g_SptestRIPToken != '[' && g_SptestRIPToken != '{')
    {
        SptestRIP_ParseError("'[' or '{' expected");
        return null;
    }
    StringMap result = SptestRIP_ParseValue();
    if (result == null)
    {
        return null;
    }
    if (!(g_SptestRIPParseFlags & JSON_DISABLE_EOF_CHECK))
    {
        SptestRIP_Scan();
        if (g_SptestRIPToken != SPTEST_JSON_TOKEN_EOF)
        {
            SptestRIP_ParseError("end of file expected");
            delete result;
            return null;
        }
    }
    return result;
}

static StringMap SptestRIP_ParseValue()
{
    if (++g_SptestRIPDepth > 2048)
    {
        SptestRIP_ParseError("maximum parsing depth reached");
        return null;
    }
    StringMap value = null;
    switch (g_SptestRIPToken)
    {
        case SPTEST_JSON_TOKEN_STRING:
        {
            value = SptestRIP_NewString(g_SptestRIPString.Clone());
        }
        case SPTEST_JSON_TOKEN_INTEGER:
        {
            value = SptestRIP_NewIntegerText(g_SptestRIPString.Clone());
        }
        case SPTEST_JSON_TOKEN_REAL:
        {
            value = SptestRIP_NewReal(g_SptestRIPReal);
        }
        case SPTEST_JSON_TOKEN_TRUE:
        {
            value = SptestRIP_NewNode(SPTEST_JSON_TRUE);
        }
        case SPTEST_JSON_TOKEN_FALSE:
        {
            value = SptestRIP_NewNode(SPTEST_JSON_FALSE);
        }
        case SPTEST_JSON_TOKEN_NULL:
        {
            value = SptestRIP_NewNode(SPTEST_JSON_NULL);
        }
        case '{':
        {
            value = SptestRIP_ParseObject();
        }
        case '[':
        {
            value = SptestRIP_ParseArray();
        }
        case SPTEST_JSON_TOKEN_INVALID:
        {
            SptestRIP_ParseError("invalid token");
        }
        default:
        {
            SptestRIP_ParseError("unexpected token");
        }
    }
    g_SptestRIPDepth--;
    return value;
}

static StringMap SptestRIP_ParseObject()
{
    StringMap obj = SptestRIP_NewNode(SPTEST_JSON_OBJECT);
    SptestRIP_Scan();
    if (g_SptestRIPToken == '}')
    {
        return obj;
    }
    for (;;)
    {
        if (g_SptestRIPToken != SPTEST_JSON_TOKEN_STRING)
        {
            SptestRIP_ParseError("string or '}' expected");
            return null;
        }
        ArrayList key = g_SptestRIPString.Clone();
        if (key.FindValue(0) != -1)
        {
            delete key;
            SptestRIP_ParseError("NUL byte in object key not supported");
            return null;
        }
        if ((g_SptestRIPParseFlags & JSON_REJECT_DUPLICATES) && SptestRIP_HasKeyText(obj, key))
        {
            delete key;
            SptestRIP_ParseError("duplicate object key");
            return null;
        }
        SptestRIP_Scan();
        if (g_SptestRIPToken != ':')
        {
            delete key;
            SptestRIP_ParseError("':' expected");
            return null;
        }
        SptestRIP_Scan();
        StringMap value = SptestRIP_ParseValue();
        if (value == null)
        {
            delete key;
            return null;
        }
        SptestRIP_ObjectSetText(obj, key, value);
        SptestRIP_Scan();
        if (g_SptestRIPToken != ',')
        {
            break;
        }
        SptestRIP_Scan();
    }
    if (g_SptestRIPToken != '}')
    {
        SptestRIP_ParseError("'}' expected");
        return null;
    }
    return obj;
}

static StringMap SptestRIP_ParseArray()
{
    StringMap array = SptestRIP_NewNode(SPTEST_JSON_ARRAY);
    SptestRIP_Scan();
    if (g_SptestRIPToken == ']')
    {
        return array;
    }
    for (;;)
    {
        StringMap value = SptestRIP_ParseValue();
        if (value == null)
        {
            return null;
        }
        SptestRIP_ArrayAppend(array, value);
        SptestRIP_Scan();
        if (g_SptestRIPToken != ',')
        {
            break;
        }
        SptestRIP_Scan();
    }
    if (g_SptestRIPToken != ']')
    {
        SptestRIP_ParseError("']' expected");
        return null;
    }
    return array;
}

/** Sets the parse error, as jansson does: the first one counts, with the token read so far. */
static void SptestRIP_ParseError(const char[] message)
{
    if (g_SptestRIPError[0] != '\0')
    {
        return;
    }
    int saved = g_SptestRIPSaved.Length;
    if (saved > 20 || (saved == 0 && g_SptestRIPStreamError))
    {
        strcopy(g_SptestRIPError, sizeof(g_SptestRIPError), message);
    }
    else if (saved > 0)
    {
        char near[24];
        SptestRIP_CopyText(g_SptestRIPSaved, near, sizeof(near));
        Format(g_SptestRIPError, sizeof(g_SptestRIPError), "%s near '%s'", message, near);
    }
    else
    {
        Format(g_SptestRIPError, sizeof(g_SptestRIPError), "%s near end of file", message);
    }
    g_SptestRIPErrorLine   = g_SptestRIPLine;
    g_SptestRIPErrorColumn = g_SptestRIPColumn;
}

/** Reads the next byte: -1 at the end of the source, -2 at a byte that does not start valid UTF-8. */
static int SptestRIP_Get()
{
    if (g_SptestRIPStreamError)
    {
        return -2;
    }
    if (g_SptestRIPCursor >= g_SptestRIPSource.Length)
    {
        return -1;
    }
    int c = g_SptestRIPSource.Get(g_SptestRIPCursor);
    if (g_SptestRIPContinuation > 0)
    {
        g_SptestRIPContinuation--;
        g_SptestRIPCursor++;
        return c;
    }
    if (c >= 0x80)
    {
        int codepoint, size = SptestRIP_DecodeUTF8(g_SptestRIPSource, g_SptestRIPCursor, codepoint);
        if (size == 0)
        {
            g_SptestRIPStreamError = true;
            if (g_SptestRIPError[0] == '\0')
            {
                Format(g_SptestRIPError, sizeof(g_SptestRIPError), "unable to decode byte 0x%x", c);
                g_SptestRIPErrorLine   = -1;
                g_SptestRIPErrorColumn = -1;
            }
            return -2;
        }
        g_SptestRIPContinuation = size - 1;
    }
    g_SptestRIPCursor++;
    if (c == '\n')
    {
        g_SptestRIPLine++;
        g_SptestRIPLastColumn = g_SptestRIPColumn;
        g_SptestRIPColumn     = 0;
    }
    else
    {
        g_SptestRIPColumn++;
    }
    return c;
}

static void SptestRIP_Unget(int c)
{
    if (c < 0)
    {
        return;
    }
    g_SptestRIPCursor--;
    g_SptestRIPContinuation = 0;
    if (c == '\n')
    {
        g_SptestRIPLine--;
        g_SptestRIPColumn = g_SptestRIPLastColumn;
    }
    else
    {
        g_SptestRIPColumn--;
    }
}

static int SptestRIP_GetSave()
{
    int c = SptestRIP_Get();
    if (c >= 0)
    {
        g_SptestRIPSaved.Push(c);
    }
    return c;
}

static void SptestRIP_UngetUnsave(int c)
{
    if (c < 0)
    {
        return;
    }
    SptestRIP_Unget(c);
    g_SptestRIPSaved.Erase(g_SptestRIPSaved.Length - 1);
}

static bool SptestRIP_SavedIs(const char[] word)
{
    int length = g_SptestRIPSaved.Length;
    if (length != strlen(word))
    {
        return false;
    }
    for (int i = 0; i < length; i++)
    {
        if (g_SptestRIPSaved.Get(i) != word[i])
        {
            return false;
        }
    }
    return true;
}

/** Reads the next token. */
static void SptestRIP_Scan()
{
    g_SptestRIPSaved.Clear();
    g_SptestRIPString.Clear();
    g_SptestRIPToken = SPTEST_JSON_TOKEN_INVALID;
    int c            = SptestRIP_Get();
    while (c == ' ' || c == '\t' || c == '\n' || c == '\r')
    {
        c = SptestRIP_Get();
    }
    if (c == -1)
    {
        g_SptestRIPToken = SPTEST_JSON_TOKEN_EOF;
        return;
    }
    if (c == -2)
    {
        return;
    }
    g_SptestRIPSaved.Push(c);
    if (c == '{' || c == '}' || c == '[' || c == ']' || c == ':' || c == ',')
    {
        g_SptestRIPToken = c;
    }
    else if (c == '"')
    {
        SptestRIP_ScanString();
    }
    else if (SptestRIP_IsDigit(c) || c == '-')
    {
        SptestRIP_ScanNumber(c);
    }
    else if (SptestRIP_IsAlpha(c))
    {
        int next = SptestRIP_GetSave();
        while (SptestRIP_IsAlpha(next))
        {
            next = SptestRIP_GetSave();
        }
        SptestRIP_UngetUnsave(next);
        if (SptestRIP_SavedIs("true"))
        {
            g_SptestRIPToken = SPTEST_JSON_TOKEN_TRUE;
        }
        else if (SptestRIP_SavedIs("false"))
        {
            g_SptestRIPToken = SPTEST_JSON_TOKEN_FALSE;
        }
        else if (SptestRIP_SavedIs("null"))
        {
            g_SptestRIPToken = SPTEST_JSON_TOKEN_NULL;
        }
    }
    else
    {
        while (g_SptestRIPContinuation > 0)
        {
            SptestRIP_GetSave(); /* the rest of the character, for the message */
        }
    }
}

/** Reads four hex digits, returning their value, or -1. */
static int SptestRIP_ScanHex()
{
    int value;
    for (int i = 0; i < 4; i++)
    {
        int c = SptestRIP_GetSave();
        if (!SptestRIP_IsHex(c))
        {
            return -1;
        }
        value = value * 16 + (SptestRIP_IsDigit(c) ? c - '0' : (c | 0x20) - 'a' + 10);
    }
    return value;
}

static void SptestRIP_ScanString()
{
    char message[64];
    int  c = SptestRIP_GetSave();
    while (c != '"')
    {
        if (c == -2)
        {
            return;
        }
        if (c == -1)
        {
            SptestRIP_ParseError("premature end of input");
            return;
        }
        if (c <= 0x1F)
        {
            SptestRIP_UngetUnsave(c);
            if (c == '\n')
            {
                SptestRIP_ParseError("unexpected newline");
            }
            else
            {
                Format(message, sizeof(message), "control character 0x%x", c);
                SptestRIP_ParseError(message);
            }
            return;
        }
        if (c != '\\')
        {
            g_SptestRIPString.Push(c);
            c = SptestRIP_GetSave();
            continue;
        }
        c = SptestRIP_GetSave();
        switch (c)
        {
            case '"', '\\', '/':
            {
                g_SptestRIPString.Push(c);
            }
            case 'b':
            {
                g_SptestRIPString.Push(8);
            }
            case 'f':
            {
                g_SptestRIPString.Push(12);
            }
            case 'n':
            {
                g_SptestRIPString.Push(10);
            }
            case 'r':
            {
                g_SptestRIPString.Push(13);
            }
            case 't':
            {
                g_SptestRIPString.Push(9);
            }
            case 'u':
            {
                int value = SptestRIP_ScanHex();
                if (value < 0)
                {
                    SptestRIP_ParseError("invalid escape");
                    return;
                }
                if (value >= 0xD800 && value <= 0xDBFF)
                {
                    int backslash = SptestRIP_GetSave(), u = backslash == '\\' ? SptestRIP_GetSave() : 0;
                    if (u != 'u')
                    {
                        strcopy(message, sizeof(message), "invalid Unicode '");
                        SptestRIP_CatEscape(message, sizeof(message), value);
                        StrCat(message, sizeof(message), "'");
                        SptestRIP_ParseError(message);
                        return;
                    }
                    int low = SptestRIP_ScanHex();
                    if (low < 0)
                    {
                        SptestRIP_ParseError("invalid escape");
                        return;
                    }
                    if (low < 0xDC00 || low > 0xDFFF)
                    {
                        strcopy(message, sizeof(message), "invalid Unicode '");
                        SptestRIP_CatEscape(message, sizeof(message), value);
                        SptestRIP_CatEscape(message, sizeof(message), low);
                        StrCat(message, sizeof(message), "'");
                        SptestRIP_ParseError(message);
                        return;
                    }
                    value = ((value - 0xD800) << 10) + (low - 0xDC00) + 0x10000;
                }
                else if (value >= 0xDC00 && value <= 0xDFFF)
                {
                    strcopy(message, sizeof(message), "invalid Unicode '");
                    SptestRIP_CatEscape(message, sizeof(message), value);
                    StrCat(message, sizeof(message), "'");
                    SptestRIP_ParseError(message);
                    return;
                }
                if (value == 0 && !(g_SptestRIPParseFlags & JSON_ALLOW_NUL))
                {
                    SptestRIP_ParseError("\\u0000 is not allowed without JSON_ALLOW_NUL");
                    return;
                }
                SptestRIP_EncodeUTF8(g_SptestRIPString, value);
            }
            default:
            {
                SptestRIP_ParseError("invalid escape");
                return;
            }
        }
        c = SptestRIP_GetSave();
    }
    g_SptestRIPToken = SPTEST_JSON_TOKEN_STRING;
}

/** Reads a number whose first character, c, is saved; leaves the token invalid when it is not one. */
static void SptestRIP_ScanNumber(int c)
{
    bool negative = c == '-';
    if (negative)
    {
        c = SptestRIP_GetSave();
    }
    if (c == '0')
    {
        c = SptestRIP_GetSave();
        if (SptestRIP_IsDigit(c))
        {
            SptestRIP_UngetUnsave(c);
            return;
        }
    }
    else if (SptestRIP_IsDigit(c))
    {
        c = SptestRIP_GetSave();
        while (SptestRIP_IsDigit(c))
        {
            c = SptestRIP_GetSave();
        }
    }
    else
    {
        SptestRIP_UngetUnsave(c);
        return;
    }

    if (!(g_SptestRIPParseFlags & JSON_DECODE_INT_AS_REAL) && c != '.' && c != 'E' && c != 'e')
    {
        SptestRIP_UngetUnsave(c);
        for (int i = negative ? 1 : 0; i < g_SptestRIPSaved.Length; i++)
        {
            g_SptestRIPString.Push(g_SptestRIPSaved.Get(i));
        }
        if (!SptestRIP_IntegerText(g_SptestRIPString, negative))
        {
            if (negative)
            {
                SptestRIP_ParseError("too big negative integer");
            }
            else
            {
                SptestRIP_ParseError("too big integer");
            }
            return;
        }
        g_SptestRIPToken = SPTEST_JSON_TOKEN_INTEGER;
        return;
    }

    if (c == '.')
    {
        c = SptestRIP_Get();
        if (!SptestRIP_IsDigit(c))
        {
            SptestRIP_Unget(c);
            return;
        }
        g_SptestRIPSaved.Push(c);
        c = SptestRIP_GetSave();
        while (SptestRIP_IsDigit(c))
        {
            c = SptestRIP_GetSave();
        }
    }
    if (c == 'E' || c == 'e')
    {
        c = SptestRIP_GetSave();
        if (c == '+' || c == '-')
        {
            c = SptestRIP_GetSave();
        }
        if (!SptestRIP_IsDigit(c))
        {
            SptestRIP_UngetUnsave(c);
            return;
        }
        c = SptestRIP_GetSave();
        while (SptestRIP_IsDigit(c))
        {
            c = SptestRIP_GetSave();
        }
    }
    SptestRIP_UngetUnsave(c);

    int length  = g_SptestRIPSaved.Length;
    char[] text = new char[length + 1];
    SptestRIP_CopyText(g_SptestRIPSaved, text, length + 1);
    float value = StringToFloat(text);
    if (((view_as<int>(value) >>> 23) & 0xFF) == 0xFF)
    {
        SptestRIP_ParseError("real number overflow");
        return;
    }
    g_SptestRIPReal  = value;
    g_SptestRIPToken = SPTEST_JSON_TOKEN_REAL;
}

/* -------------------------------------------------------- JSON natives -- */

static bool SptestRIP_ToString(JSON self, char[] buffer, int maxlength, int flags)
{
    ArrayList out = SptestRIP_Dump(SptestRIP_Json(self), flags);
    if (out == null)
    {
        return false;
    }
    SptestRIP_CopyText(out, buffer, maxlength);
    delete out;
    return true;
}

static bool SptestRIP_ToFile(JSON self, const char[] file, int flags)
{
    ArrayList out = SptestRIP_Dump(SptestRIP_Json(self), flags);
    if (out == null)
    {
        return false;
    }
    SptestRIP_WriteFile(file, out);
    return true;
}

static JSON SptestRIP_FromString(const char[] buffer, int flags)
{
    ArrayList source = SptestRIP_Text(buffer);
    StringMap node   = SptestRIP_Parse(source, flags);
    delete source;
    if (node == null)
    {
        ThrowError("Invalid JSON in line %d, column %d: %s", g_SptestRIPErrorLine, g_SptestRIPErrorColumn, g_SptestRIPError);
    }
    return view_as<JSON>(node);
}

static JSON SptestRIP_FromFile(const char[] file, int flags)
{
    ArrayList source;
    if (!g_SptestRIPFiles.GetValue(file, source))
    {
        ThrowError("Invalid JSON in line -1, column -1: unable to open %s: No such file or directory", file);
    }
    StringMap node = SptestRIP_Parse(source, flags);
    if (node == null)
    {
        ThrowError("Invalid JSON in line %d, column %d: %s", g_SptestRIPErrorLine, g_SptestRIPErrorColumn, g_SptestRIPError);
    }
    return view_as<JSON>(node);
}

static JSONObject SptestRIP_CreateObject()
{
    return view_as<JSONObject>(SptestRIP_NewNode(SPTEST_JSON_OBJECT));
}

static int SptestRIP_ObjectSize(JSONObject self)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_Type(obj) == SPTEST_JSON_OBJECT ? SptestRIP_Items(obj).Length : 0;
}

/** The object's value at key, raising RIPExt's error when there is none. */
static StringMap SptestRIP_ObjectValue(JSONObject self, const char[] key)
{
    StringMap value = SptestRIP_ObjectGet(SptestRIP_Json(self), key);
    if (value == null)
    {
        ThrowError("Could not retrieve value for key '%s'", key);
    }
    return value;
}

static JSON SptestRIP_ObjectGetValue(JSONObject self, const char[] key)
{
    return view_as<JSON>(CloneHandle(SptestRIP_ObjectValue(self, key)));
}

static bool SptestRIP_ObjectGetBool(JSONObject self, const char[] key)
{
    return SptestRIP_Type(SptestRIP_ObjectValue(self, key)) == SPTEST_JSON_TRUE;
}

static float SptestRIP_ObjectGetFloat(JSONObject self, const char[] key)
{
    return SptestRIP_NumberValue(SptestRIP_ObjectValue(self, key));
}

static int SptestRIP_ObjectGetInt(JSONObject self, const char[] key)
{
    return SptestRIP_IntValue(SptestRIP_ObjectValue(self, key));
}

static bool SptestRIP_ObjectGetInt64(JSONObject self, const char[] key, char[] buffer, int maxlength)
{
    StringMap value = SptestRIP_ObjectGet(SptestRIP_Json(self), key);
    if (value == null)
    {
        return false;
    }
    SptestRIP_Int64Value(value, buffer, maxlength);
    return true;
}

static bool SptestRIP_ObjectGetString(JSONObject self, const char[] key, char[] buffer, int maxlength)
{
    StringMap value = SptestRIP_ObjectGet(SptestRIP_Json(self), key);
    return value != null && SptestRIP_StringValue(value, buffer, maxlength);
}

static bool SptestRIP_ObjectIsNull(JSONObject self, const char[] key)
{
    return SptestRIP_Type(SptestRIP_ObjectValue(self, key)) == SPTEST_JSON_NULL;
}

static bool SptestRIP_ObjectHasKey(JSONObject self, const char[] key)
{
    return SptestRIP_ObjectGet(SptestRIP_Json(self), key) != null;
}

static bool SptestRIP_ObjectSetValue(JSONObject self, const char[] key, JSON value)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, view_as<StringMap>(CloneHandle(SptestRIP_Json(value))));
}

static bool SptestRIP_ObjectSetBool(JSONObject self, const char[] key, bool value)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, SptestRIP_NewNode(value ? SPTEST_JSON_TRUE : SPTEST_JSON_FALSE));
}

static bool SptestRIP_ObjectSetFloat(JSONObject self, const char[] key, float value)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, SptestRIP_NewReal(value));
}

static bool SptestRIP_ObjectSetInt(JSONObject self, const char[] key, int value)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, SptestRIP_NewInteger(value));
}

static bool SptestRIP_ObjectSetInt64(JSONObject self, const char[] key, const char[] value)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, SptestRIP_NewInteger64(value));
}

static bool SptestRIP_ObjectSetNull(JSONObject self, const char[] key)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, SptestRIP_NewNode(SPTEST_JSON_NULL));
}

static bool SptestRIP_ObjectSetString(JSONObject self, const char[] key, const char[] value)
{
    StringMap obj = SptestRIP_Json(self);
    return SptestRIP_ObjectSet(obj, key, SptestRIP_NewString(SptestRIP_Text(value)));
}

static bool SptestRIP_ObjectRemoveKey(JSONObject self, const char[] key)
{
    return SptestRIP_ObjectRemove(SptestRIP_Json(self), key);
}

static bool SptestRIP_ObjectClearKeys(JSONObject self)
{
    return SptestRIP_ObjectClear(SptestRIP_Json(self));
}

static JSONObjectKeys SptestRIP_ObjectKeys(JSONObject self)
{
    StringMap obj  = SptestRIP_Json(self);
    StringMap keys = SptestRIP_NewHandle(SPTEST_RIP_KEYS);
    keys.SetValue("object", CloneHandle(obj));
    keys.SetValue("pos", 0);
    return view_as<JSONObjectKeys>(keys);
}

static bool SptestRIP_ReadKey(JSONObjectKeys self, char[] buffer, int maxlength)
{
    StringMap keys = SptestRIP_Read(self, SPTEST_RIP_KEYS, "object keys"), obj;
    int       pos;
    keys.GetValue("object", obj);
    keys.GetValue("pos", pos);
    if (SptestRIP_Type(obj) != SPTEST_JSON_OBJECT || pos >= SptestRIP_Items(obj).Length)
    {
        return false;
    }
    StringMap entry = SptestRIP_Items(obj).Get(pos);
    ArrayList key;
    entry.GetValue("key", key);
    SptestRIP_CopyText(key, buffer, maxlength);
    keys.SetValue("pos", pos + 1);
    return true;
}

static JSONArray SptestRIP_CreateArray()
{
    return view_as<JSONArray>(SptestRIP_NewNode(SPTEST_JSON_ARRAY));
}

static int SptestRIP_ArrayLength(JSONArray self)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_Type(array) == SPTEST_JSON_ARRAY ? SptestRIP_Items(array).Length : 0;
}

/** The array's value at index, raising RIPExt's error when there is none. */
static StringMap SptestRIP_ArrayValue(JSONArray self, int index)
{
    StringMap value = SptestRIP_ArrayGet(SptestRIP_Json(self), index);
    if (value == null)
    {
        ThrowError("Could not retrieve value at index %d", index);
    }
    return value;
}

static JSON SptestRIP_ArrayGetValue(JSONArray self, int index)
{
    return view_as<JSON>(CloneHandle(SptestRIP_ArrayValue(self, index)));
}

static bool SptestRIP_ArrayGetBool(JSONArray self, int index)
{
    return SptestRIP_Type(SptestRIP_ArrayValue(self, index)) == SPTEST_JSON_TRUE;
}

static float SptestRIP_ArrayGetFloat(JSONArray self, int index)
{
    return SptestRIP_NumberValue(SptestRIP_ArrayValue(self, index));
}

static int SptestRIP_ArrayGetInt(JSONArray self, int index)
{
    return SptestRIP_IntValue(SptestRIP_ArrayValue(self, index));
}

static void SptestRIP_ArrayGetInt64(JSONArray self, int index, char[] buffer, int maxlength)
{
    SptestRIP_Int64Value(SptestRIP_ArrayValue(self, index), buffer, maxlength);
}

static bool SptestRIP_ArrayGetString(JSONArray self, int index, char[] buffer, int maxlength)
{
    return SptestRIP_StringValue(SptestRIP_ArrayValue(self, index), buffer, maxlength);
}

static bool SptestRIP_ArrayIsNull(JSONArray self, int index)
{
    return SptestRIP_Type(SptestRIP_ArrayValue(self, index)) == SPTEST_JSON_NULL;
}

static bool SptestRIP_ArraySetValue(JSONArray self, int index, JSON value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, view_as<StringMap>(CloneHandle(SptestRIP_Json(value))));
}

static bool SptestRIP_ArraySetBool(JSONArray self, int index, bool value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, SptestRIP_NewNode(value ? SPTEST_JSON_TRUE : SPTEST_JSON_FALSE));
}

static bool SptestRIP_ArraySetFloat(JSONArray self, int index, float value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, SptestRIP_NewReal(value));
}

static bool SptestRIP_ArraySetInt(JSONArray self, int index, int value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, SptestRIP_NewInteger(value));
}

static bool SptestRIP_ArraySetInt64(JSONArray self, int index, const char[] value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, SptestRIP_NewInteger64(value));
}

static bool SptestRIP_ArraySetNull(JSONArray self, int index)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, SptestRIP_NewNode(SPTEST_JSON_NULL));
}

static bool SptestRIP_ArraySetString(JSONArray self, int index, const char[] value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArraySet(array, index, SptestRIP_NewString(SptestRIP_Text(value)));
}

static bool SptestRIP_ArrayPush(JSONArray self, JSON value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, view_as<StringMap>(CloneHandle(SptestRIP_Json(value))));
}

static bool SptestRIP_ArrayPushBool(JSONArray self, bool value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, SptestRIP_NewNode(value ? SPTEST_JSON_TRUE : SPTEST_JSON_FALSE));
}

static bool SptestRIP_ArrayPushFloat(JSONArray self, float value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, SptestRIP_NewReal(value));
}

static bool SptestRIP_ArrayPushInt(JSONArray self, int value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, SptestRIP_NewInteger(value));
}

static bool SptestRIP_ArrayPushInt64(JSONArray self, const char[] value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, SptestRIP_NewInteger64(value));
}

static bool SptestRIP_ArrayPushNull(JSONArray self)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, SptestRIP_NewNode(SPTEST_JSON_NULL));
}

static bool SptestRIP_ArrayPushString(JSONArray self, const char[] value)
{
    StringMap array = SptestRIP_Json(self);
    return SptestRIP_ArrayAppend(array, SptestRIP_NewString(SptestRIP_Text(value)));
}

static bool SptestRIP_ArrayRemoveIndex(JSONArray self, int index)
{
    return SptestRIP_ArrayRemove(SptestRIP_Json(self), index);
}

static bool SptestRIP_ArrayClearItems(JSONArray self)
{
    return SptestRIP_ArrayClear(SptestRIP_Json(self));
}

/* --------------------------------------------------------------- files -- */

/** Stores contents (a text it takes) as the file at path. */
static void SptestRIP_WriteFile(const char[] path, ArrayList contents)
{
    ArrayList old;
    if (g_SptestRIPFiles.GetValue(path, old))
    {
        delete old;
    }
    g_SptestRIPFiles.SetValue(path, contents);
}

/* ------------------------------------------------------------ requests -- */

/*
 * A request performed is a StringMap of its "method", "url" (text, with the
 * query), "headers" (a StringMap by lowercased name), "body" (text), "send"
 * (SPTEST_RIP_SEND_*), "path", "callback" (in a DataPack, as a StringMap
 * cannot give a function back) and "value".
 */

static StringMap SptestRIP_Sent(int request)
{
    int count = g_SptestRIPRequests.Length;
    int index = request < 0 ? request + count : request;
    if (index < 0 || index >= count)
    {
        SPTest_Fail("RIPExt: there is no request %d (the plugin made %d)", request, count);
    }
    return g_SptestRIPRequests.Get(index);
}

static bool SptestRIP_Matches(StringMap sent, const char[] method, const char[] url)
{
    if (method[0] != '\0')
    {
        char sentMethod[16];
        sent.GetString("method", sentMethod, sizeof(sentMethod));
        if (!StrEqual(sentMethod, method))
        {
            return false;
        }
    }
    ArrayList text;
    sent.GetValue("url", text);
    int length = text.Length, i;
    for (i = 0; i < length && url[i] != '\0'; i++)
    {
        if (text.Get(i) != (url[i] & 0xFF))
        {
            return false;
        }
    }
    if (url[i] != '\0')
    {
        return false;
    }
    return i == length || (text.Get(i) == '?' && FindCharInString(url, '?') == -1);
}

/** Lists the requests made, as "GET url, POST url", or "none". */
static void SptestRIP_DescribeRequests(char[] buffer, int maxlength)
{
    strcopy(buffer, maxlength, g_SptestRIPRequests.Length == 0 ? "none" : "");
    for (int i = 0; i < g_SptestRIPRequests.Length; i++)
    {
        StringMap sent = g_SptestRIPRequests.Get(i);
        char      method[16], url[256];
        ArrayList text;
        sent.GetString("method", method, sizeof(method));
        sent.GetValue("url", text);
        SptestRIP_CopyText(text, url, sizeof(url));
        Format(buffer, maxlength, "%s%s%s %s", buffer, i > 0 ? ", " : "", method, url);
    }
}

/** Parses "Name: value" lines into a StringMap by lowercased name. */
static StringMap SptestRIP_ParseHeaders(const char[] headers)
{
    StringMap parsed = new StringMap();
    int       length = strlen(headers);
    for (int start = 0; start < length;)
    {
        int end = start, colon;
        while (end < length && headers[end] != '\n')
        {
            end++;
        }
        for (colon = start; colon < end && headers[colon] != ':'; colon++) {}
        if (colon < end && colon > start)
        {
            char[] name = new char[colon - start + 1];
            for (int i = start; i < colon; i++)
            {
                name[i - start] = (headers[i] >= 'A' && headers[i] <= 'Z') ? headers[i] + 32 : headers[i];
            }
            int valueStart = colon + 1, valueEnd = end;
            while (valueStart < end && headers[valueStart] == ' ')
            {
                valueStart++;
            }
            if (valueEnd > valueStart && headers[valueEnd - 1] == '\r')
            {
                valueEnd--;
            }
            char[] value = new char[valueEnd - valueStart + 1];
            for (int i = valueStart; i < valueEnd; i++)
            {
                value[i - valueStart] = headers[i];
            }
            parsed.SetString(name, value);
        }
        start = end + 1;
    }
    return parsed;
}

static void SptestRIP_SetHeader(StringMap headers, const char[] name, const char[] value)
{
    char[] lower = new char[strlen(name) + 1];
    SptestRIP_Lowercase(name, lower);
    headers.SetString(lower, value);
}

/** Appends s escaped as curl_easy_escape escapes it (RFC 3986). */
static void SptestRIP_AppendEscaped(ArrayList out, const char[] s)
{
    char hex[] = "0123456789ABCDEF";
    for (int i = 0; s[i] != '\0'; i++)
    {
        int c = s[i] & 0xFF;
        if (SptestRIP_IsAlpha(c) || SptestRIP_IsDigit(c) || c == '-' || c == '.' || c == '_' || c == '~')
        {
            out.Push(c);
        }
        else
        {
            out.Push('%');
            out.Push(hex[c >> 4]);
            out.Push(hex[c & 0xF]);
        }
    }
}

static void SptestRIP_AppendBase64(ArrayList out, ArrayList data)
{
    char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    int  length     = data.Length;
    for (int i = 0; i < length; i += 3)
    {
        int b1 = i + 1 < length ? data.Get(i + 1) : 0, b2 = i + 2 < length ? data.Get(i + 2) : 0;
        int triple = (data.Get(i) << 16) | (b1 << 8) | b2;
        out.Push(alphabet[(triple >> 18) & 0x3F]);
        out.Push(alphabet[(triple >> 12) & 0x3F]);
        out.Push(i + 1 < length ? view_as<int>(alphabet[(triple >> 6) & 0x3F]) : '=');
        out.Push(i + 2 < length ? view_as<int>(alphabet[triple & 0x3F]) : '=');
    }
}

/** Sets the Accept and Content-Type headers a request of send gets, overriding force or else only missing ones. */
static void SptestRIP_ContentHeaders(StringMap headers, int send, bool force)
{
    char accept[24] = "application/json", type[40] = "application/json";
    if (send == SPTEST_RIP_SEND_DOWNLOAD || send == SPTEST_RIP_SEND_UPLOAD)
    {
        strcopy(accept, sizeof(accept), "*/*");
        strcopy(type, sizeof(type), "application/octet-stream");
    }
    else if (send == SPTEST_RIP_SEND_FORM)
    {
        strcopy(type, sizeof(type), "application/x-www-form-urlencoded");
    }
    if (force || !headers.ContainsKey("accept"))
    {
        headers.SetString("accept", accept);
    }
    if (force || !headers.ContainsKey("content-type"))
    {
        headers.SetString("content-type", type);
    }
}

/** Records a request performed and leaves it waiting for a response. */
static void SptestRIP_Send(const char[] method, ArrayList url, StringMap headers, ArrayList body, int send,
                           const char[] path, Function callback, any value)
{
    StringMap sent = new StringMap();
    sent.SetString("method", method);
    sent.SetValue("url", url);
    sent.SetValue("headers", headers);
    sent.SetValue("body", body);
    sent.SetValue("send", send);
    sent.SetString("path", path);
    DataPack pack = new DataPack();
    pack.WriteFunction(callback);
    sent.SetValue("callback", pack);
    sent.SetValue("value", value);
    g_SptestRIPRequests.Push(sent);
    g_SptestRIPWaiting.Push(sent);
    SptestRIP_QueueAnswers();
}

/** The body a request of send sends: data encoded, the form, or the file at path (null when it is missing). */
static ArrayList SptestRIP_Body(int send, StringMap data, ArrayList form, const char[] path)
{
    if (send == SPTEST_RIP_SEND_UPLOAD)
    {
        ArrayList file;
        if (!g_SptestRIPFiles.GetValue(path, file))
        {
            return null;
        }
        return file.Clone();
    }
    if (send == SPTEST_RIP_SEND_FORM)
    {
        return form.Clone();
    }
    if (data != null)
    {
        ArrayList body = SptestRIP_Dump(data, 0);
        return body == null ? new ArrayList() : body;
    }
    return new ArrayList();
}

/** Performs the HTTPRequest self, closing it as RIPExt does. Data is checked when withData. */
static void SptestRIP_Perform(HTTPRequest self, const char[] method, bool withData, JSON data, int send,
                              const char[] path, Function callback, any value)
{
    StringMap request = SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest");
    StringMap node    = withData ? SptestRIP_Json(data) : null;
    ArrayList form, base, query;
    StringMap own;
    request.GetValue("form", form);
    request.GetValue("url", base);
    request.GetValue("query", query);
    request.GetValue("headers", own);

    ArrayList body = SptestRIP_Body(send, node, form, path);
    if (body == null)
    {
        CloseHandle(self);
        LogError("Could not open file %s.", path);
        return;
    }
    ArrayList url = base.Clone();
    SptestRIP_AppendText(url, query);
    StringMap headers = own.Clone();
    if (send != SPTEST_RIP_SEND_JSON)
    {
        SptestRIP_ContentHeaders(headers, send, true);
    }
    bool basicAuth;
    if (request.GetValue("basicAuth", basicAuth) && basicAuth && !headers.ContainsKey("authorization"))
    {
        char username[256], password[256];
        request.GetString("username", username, sizeof(username));
        request.GetString("password", password, sizeof(password));
        ArrayList credentials = SptestRIP_Text(username), authorization = SptestRIP_Text("Basic ");
        credentials.Push(':');
        SptestRIP_Append(credentials, password);
        SptestRIP_AppendBase64(authorization, credentials);
        char[] header = new char[authorization.Length + 1];
        SptestRIP_CopyText(authorization, header, authorization.Length + 1);
        headers.SetString("authorization", header);
        delete credentials;
        delete authorization;
    }
    CloseHandle(self);
    SptestRIP_Send(method, url, headers, body, send, path, callback, value);
}

/** Performs a request of the HTTPClient self to endpoint. */
static void SptestRIP_ClientPerform(HTTPClient self, const char[] method, const char[] endpoint, bool withData,
                                    JSON data, int send, const char[] path, Function callback, any value)
{
    StringMap client = SptestRIP_Read(self, SPTEST_RIP_CLIENT, "HTTP client");
    StringMap node   = withData ? SptestRIP_Json(data) : null;
    ArrayList body   = SptestRIP_Body(send, node, null, path);
    if (body == null)
    {
        LogError("Could not open file %s.", path);
        return;
    }
    ArrayList base;
    StringMap own;
    client.GetValue("url", base);
    client.GetValue("headers", own);
    ArrayList url = base.Clone();
    url.Push('/');
    SptestRIP_Append(url, endpoint);
    StringMap headers = own.Clone();
    SptestRIP_ContentHeaders(headers, send, false);
    SptestRIP_Send(method, url, headers, body, send, path, callback, value);
}

/** Answers the waiting requests a response set with RIPExtFake_SetResponse matches on the next frame. */
static void SptestRIP_QueueAnswers()
{
    if (g_SptestRIPAnswerQueued || g_SptestRIPResponses.Length == 0)
    {
        return;
    }
    g_SptestRIPAnswerQueued = true;
    RequestFrame(SptestRIP_AnswerWaiting);
}

static void SptestRIP_AnswerWaiting(any unused)
{
    g_SptestRIPAnswerQueued = false;
    ArrayList waiting       = g_SptestRIPWaiting.Clone();
    for (int i = 0; i < waiting.Length; i++)
    {
        StringMap sent = waiting.Get(i), response = SptestRIP_ResponseFor(sent);
        if (response != null && g_SptestRIPWaiting.FindValue(sent) != -1)
        {
            HTTPStatus status;
            ArrayList  body;
            StringMap  headers;
            response.GetValue("status", status);
            response.GetValue("body", body);
            response.GetValue("headers", headers);
            SptestRIP_Answer(sent, status, body, headers, "");
        }
    }
    delete waiting;
}

/** The last response set with RIPExtFake_SetResponse that matches the request, or null. */
static StringMap SptestRIP_ResponseFor(StringMap sent)
{
    for (int i = g_SptestRIPResponses.Length - 1; i >= 0; i--)
    {
        StringMap response = g_SptestRIPResponses.Get(i);
        char      method[16], url[2048];
        response.GetString("method", method, sizeof(method));
        response.GetString("url", url, sizeof(url));
        if (SptestRIP_Matches(sent, method, url))
        {
            return response;
        }
    }
    return null;
}

/** Answers a request, running its callback, as RIPExt does when cURL completes it. */
static void SptestRIP_Answer(StringMap sent, HTTPStatus status, ArrayList body, StringMap headers, const char[] error)
{
    int index = g_SptestRIPWaiting.FindValue(sent), send;
    if (index != -1)
    {
        g_SptestRIPWaiting.Erase(index);
    }
    DataPack pack;
    any      value;
    sent.GetValue("send", send);
    sent.GetValue("callback", pack);
    sent.GetValue("value", value);
    pack.Reset();
    Function callback = pack.ReadFunction();

    if (send == SPTEST_RIP_SEND_DOWNLOAD || send == SPTEST_RIP_SEND_UPLOAD)
    {
        if (send == SPTEST_RIP_SEND_DOWNLOAD)
        {
            char path[PLATFORM_MAX_PATH];
            sent.GetString("path", path, sizeof(path));
            SptestRIP_WriteFile(path, body.Clone());
        }
        Call_StartFunction(null, callback);
        Call_PushCell(status);
        Call_PushCell(value);
        Call_PushString(error);
        Call_Finish();
        return;
    }

    StringMap response = SptestRIP_NewHandle(SPTEST_RIP_RESPONSE);
    response.SetValue("status", status);
    response.SetValue("body", body.Clone());
    response.SetValue("headers", headers.Clone());
    Call_StartFunction(null, callback);
    Call_PushCell(response);
    Call_PushCell(value);
    Call_PushString(error);
    Call_Finish();
    Handle data;
    if (response.GetValue("data", data))
    {
        CloseHandle(data);
    }
    delete response;
}

/* -------------------------------------------------------- HTTP natives -- */

static HTTPRequest SptestRIP_CreateRequest(const char[] url)
{
    if (url[0] == '\0')
    {
        ThrowError("URL cannot be empty.");
    }
    StringMap request = SptestRIP_NewHandle(SPTEST_RIP_REQUEST);
    StringMap headers = new StringMap();
    SptestRIP_ContentHeaders(headers, SPTEST_RIP_SEND_JSON, true);
    request.SetValue("url", SptestRIP_Text(url));
    request.SetValue("query", new ArrayList());
    request.SetValue("form", new ArrayList());
    request.SetValue("headers", headers);
    request.SetValue("ConnectTimeout", 10);
    request.SetValue("MaxRedirects", 5);
    request.SetValue("MaxRecvSpeed", 0);
    request.SetValue("MaxSendSpeed", 0);
    request.SetValue("Timeout", 30);
    return view_as<HTTPRequest>(request);
}

static void SptestRIP_AppendFormParam(HTTPRequest self, const char[] name, const char[] format, any...)
{
    StringMap request = SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest");
    if (name[0] == '\0')
    {
        ThrowError("Parameter name cannot be empty.");
    }
    char value[SPTEST_RIP_MAX_VALUE];
    VFormat(value, sizeof(value), format, 4);
    ArrayList form;
    request.GetValue("form", form);
    if (form.Length > 0)
    {
        form.Push('&');
    }
    SptestRIP_AppendEscaped(form, name);
    form.Push('=');
    SptestRIP_AppendEscaped(form, value);
}

static void SptestRIP_AppendQueryParam(HTTPRequest self, const char[] name, const char[] format, any...)
{
    StringMap request = SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest");
    if (name[0] == '\0')
    {
        ThrowError("Parameter name cannot be empty.");
    }
    char value[SPTEST_RIP_MAX_VALUE];
    VFormat(value, sizeof(value), format, 4);
    ArrayList query;
    request.GetValue("query", query);
    query.Push(query.Length == 0 ? '?' : '&');
    SptestRIP_AppendEscaped(query, name);
    query.Push('=');
    SptestRIP_AppendEscaped(query, value);
}

static void SptestRIP_SetBasicAuth(HTTPRequest self, const char[] username, const char[] password)
{
    StringMap request = SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest");
    request.SetValue("basicAuth", true);
    request.SetString("username", username);
    request.SetString("password", password);
}

static void SptestRIP_SetRequestHeader(HTTPRequest self, const char[] name, const char[] format, any...)
{
    StringMap request = SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest");
    if (name[0] == '\0')
    {
        ThrowError("Header name cannot be empty.");
    }
    char value[SPTEST_RIP_MAX_VALUE];
    VFormat(value, sizeof(value), format, 4);
    StringMap headers;
    request.GetValue("headers", headers);
    SptestRIP_SetHeader(headers, name, value);
}

static void SptestRIP_RequestGet(HTTPRequest self, Function callback, any value)
{
    SptestRIP_Perform(self, "GET", false, null, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_RequestPost(HTTPRequest self, JSON data, Function callback, any value)
{
    SptestRIP_Perform(self, "POST", true, data, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_RequestPut(HTTPRequest self, JSON data, Function callback, any value)
{
    SptestRIP_Perform(self, "PUT", true, data, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_RequestPatch(HTTPRequest self, JSON data, Function callback, any value)
{
    SptestRIP_Perform(self, "PATCH", true, data, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_RequestDelete(HTTPRequest self, Function callback, any value)
{
    SptestRIP_Perform(self, "DELETE", false, null, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_RequestDownloadFile(HTTPRequest self, const char[] path, Function callback, any value)
{
    SptestRIP_Perform(self, "GET", false, null, SPTEST_RIP_SEND_DOWNLOAD, path, callback, value);
}

static void SptestRIP_RequestUploadFile(HTTPRequest self, const char[] path, Function callback, any value)
{
    SptestRIP_Perform(self, "PUT", false, null, SPTEST_RIP_SEND_UPLOAD, path, callback, value);
}

static void SptestRIP_RequestPostForm(HTTPRequest self, Function callback, any value)
{
    SptestRIP_Perform(self, "POST", false, null, SPTEST_RIP_SEND_FORM, "", callback, value);
}

static int SptestRIP_RequestSetting(HTTPRequest self, const char[] name)
{
    int value;
    SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest").GetValue(name, value);
    return value;
}

static void SptestRIP_SetRequestSetting(HTTPRequest self, const char[] name, int value)
{
    SptestRIP_Read(self, SPTEST_RIP_REQUEST, "HTTPRequest").SetValue(name, value);
}

static int SptestRIP_GetConnectTimeout(HTTPRequest self)
{
    return SptestRIP_RequestSetting(self, "ConnectTimeout");
}

static void SptestRIP_SetConnectTimeout(HTTPRequest self, int value)
{
    SptestRIP_SetRequestSetting(self, "ConnectTimeout", value);
}

static int SptestRIP_GetMaxRedirects(HTTPRequest self)
{
    return SptestRIP_RequestSetting(self, "MaxRedirects");
}

static void SptestRIP_SetMaxRedirects(HTTPRequest self, int value)
{
    SptestRIP_SetRequestSetting(self, "MaxRedirects", value);
}

static int SptestRIP_GetMaxRecvSpeed(HTTPRequest self)
{
    return SptestRIP_RequestSetting(self, "MaxRecvSpeed");
}

static void SptestRIP_SetMaxRecvSpeed(HTTPRequest self, int value)
{
    SptestRIP_SetRequestSetting(self, "MaxRecvSpeed", value);
}

static int SptestRIP_GetMaxSendSpeed(HTTPRequest self)
{
    return SptestRIP_RequestSetting(self, "MaxSendSpeed");
}

static void SptestRIP_SetMaxSendSpeed(HTTPRequest self, int value)
{
    SptestRIP_SetRequestSetting(self, "MaxSendSpeed", value);
}

static int SptestRIP_GetTimeout(HTTPRequest self)
{
    return SptestRIP_RequestSetting(self, "Timeout");
}

static void SptestRIP_SetTimeout(HTTPRequest self, int value)
{
    SptestRIP_SetRequestSetting(self, "Timeout", value);
}

static StringMap SptestRIP_Response(HTTPResponse self)
{
    return SptestRIP_Read(view_as<Handle>(self), SPTEST_RIP_RESPONSE, "HTTP response");
}

static JSON SptestRIP_ResponseData(HTTPResponse self)
{
    StringMap response = SptestRIP_Response(self);
    JSON      data;
    if (response.GetValue("data", data))
    {
        return data;
    }
    ArrayList body;
    response.GetValue("body", body);
    StringMap node = SptestRIP_Parse(body, 0);
    if (node == null)
    {
        ThrowError("Invalid JSON in line %d, column %d: %s", g_SptestRIPErrorLine, g_SptestRIPErrorColumn, g_SptestRIPError);
    }
    response.SetValue("data", node);
    return view_as<JSON>(node);
}

static HTTPStatus SptestRIP_ResponseStatus(HTTPResponse self)
{
    HTTPStatus status;
    SptestRIP_Response(self).GetValue("status", status);
    return status;
}

static bool SptestRIP_ResponseGetHeader(HTTPResponse self, const char[] name, char[] buffer, int maxlength)
{
    StringMap headers;
    SptestRIP_Response(self).GetValue("headers", headers);
    char[] lower = new char[strlen(name) + 1];
    SptestRIP_Lowercase(name, lower);
    return headers.GetString(lower, buffer, maxlength);
}

static HTTPClient SptestRIP_CreateClient(const char[] baseURL)
{
    if (baseURL[0] == '\0')
    {
        ThrowError("Base URL cannot be empty.");
    }
    StringMap client = SptestRIP_NewHandle(SPTEST_RIP_CLIENT);
    client.SetValue("url", SptestRIP_Text(baseURL));
    client.SetValue("headers", new StringMap());
    client.SetValue("ConnectTimeout", 10);
    client.SetValue("FollowLocation", true);
    client.SetValue("Timeout", 30);
    client.SetValue("MaxSendSpeed", 0);
    client.SetValue("MaxRecvSpeed", 0);
    return view_as<HTTPClient>(client);
}

static void SptestRIP_SetClientHeader(HTTPClient self, const char[] name, const char[] value)
{
    StringMap headers;
    SptestRIP_Read(self, SPTEST_RIP_CLIENT, "HTTP client").GetValue("headers", headers);
    SptestRIP_SetHeader(headers, name, value);
}

static void SptestRIP_ClientGet(HTTPClient self, const char[] endpoint, Function callback, any value)
{
    SptestRIP_ClientPerform(self, "GET", endpoint, false, null, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_ClientPost(HTTPClient self, const char[] endpoint, JSON data, Function callback, any value)
{
    SptestRIP_ClientPerform(self, "POST", endpoint, true, data, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_ClientPut(HTTPClient self, const char[] endpoint, JSON data, Function callback, any value)
{
    SptestRIP_ClientPerform(self, "PUT", endpoint, true, data, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_ClientPatch(HTTPClient self, const char[] endpoint, JSON data, Function callback, any value)
{
    SptestRIP_ClientPerform(self, "PATCH", endpoint, true, data, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_ClientDelete(HTTPClient self, const char[] endpoint, Function callback, any value)
{
    SptestRIP_ClientPerform(self, "DELETE", endpoint, false, null, SPTEST_RIP_SEND_JSON, "", callback, value);
}

static void SptestRIP_ClientDownloadFile(HTTPClient self, const char[] endpoint, const char[] path, Function callback,
                                         any value)
{
    SptestRIP_ClientPerform(self, "GET", endpoint, false, null, SPTEST_RIP_SEND_DOWNLOAD, path, callback, value);
}

static void SptestRIP_ClientUploadFile(HTTPClient self, const char[] endpoint, const char[] path, Function callback,
                                       any value)
{
    SptestRIP_ClientPerform(self, "PUT", endpoint, false, null, SPTEST_RIP_SEND_UPLOAD, path, callback, value);
}

static any SptestRIP_ClientSetting(HTTPClient self, const char[] name)
{
    any value;
    SptestRIP_Read(self, SPTEST_RIP_CLIENT, "HTTP client").GetValue(name, value);
    return value;
}

static void SptestRIP_SetClientSetting(HTTPClient self, const char[] name, any value)
{
    SptestRIP_Read(self, SPTEST_RIP_CLIENT, "HTTP client").SetValue(name, value);
}

static int SptestRIP_GetClientConnectTimeout(HTTPClient self)
{
    return SptestRIP_ClientSetting(self, "ConnectTimeout");
}

static void SptestRIP_SetClientConnectTimeout(HTTPClient self, int value)
{
    SptestRIP_SetClientSetting(self, "ConnectTimeout", value);
}

static bool SptestRIP_GetClientFollowLocation(HTTPClient self)
{
    return SptestRIP_ClientSetting(self, "FollowLocation");
}

static void SptestRIP_SetClientFollowLocation(HTTPClient self, bool value)
{
    SptestRIP_SetClientSetting(self, "FollowLocation", value);
}

static int SptestRIP_GetClientTimeout(HTTPClient self)
{
    return SptestRIP_ClientSetting(self, "Timeout");
}

static void SptestRIP_SetClientTimeout(HTTPClient self, int value)
{
    SptestRIP_SetClientSetting(self, "Timeout", value);
}

static int SptestRIP_GetClientMaxSendSpeed(HTTPClient self)
{
    return SptestRIP_ClientSetting(self, "MaxSendSpeed");
}

static void SptestRIP_SetClientMaxSendSpeed(HTTPClient self, int value)
{
    SptestRIP_SetClientSetting(self, "MaxSendSpeed", value);
}

static int SptestRIP_GetClientMaxRecvSpeed(HTTPClient self)
{
    return SptestRIP_ClientSetting(self, "MaxRecvSpeed");
}

static void SptestRIP_SetClientMaxRecvSpeed(HTTPClient self, int value)
{
    SptestRIP_SetClientSetting(self, "MaxRecvSpeed", value);
}

public void __sptest_setup_ripext()
{
    g_SptestRIPNextId       = 0;
    g_SptestRIPRequests     = new ArrayList();
    g_SptestRIPWaiting      = new ArrayList();
    g_SptestRIPResponses    = new ArrayList();
    g_SptestRIPFiles        = new StringMap();
    g_SptestRIPAnswerQueued = false;
    SPTest_AddLibrary("ripext");

    SPTest_MockNativeIfUsed("JSON.ToString", SptestRIP_ToString);
    SPTest_MockNativeIfUsed("JSON.ToFile", SptestRIP_ToFile);

    SPTest_MockNativeIfUsed("JSONObject.JSONObject", SptestRIP_CreateObject);
    SPTest_MockNativeIfUsed("JSONObject.FromString", SptestRIP_FromString);
    SPTest_MockNativeIfUsed("JSONObject.FromFile", SptestRIP_FromFile);
    SPTest_MockNativeIfUsed("JSONObject.Size.get", SptestRIP_ObjectSize);
    SPTest_MockNativeIfUsed("JSONObject.Get", SptestRIP_ObjectGetValue);
    SPTest_MockNativeIfUsed("JSONObject.GetBool", SptestRIP_ObjectGetBool);
    SPTest_MockNativeIfUsed("JSONObject.GetFloat", SptestRIP_ObjectGetFloat);
    SPTest_MockNativeIfUsed("JSONObject.GetInt", SptestRIP_ObjectGetInt);
    SPTest_MockNativeIfUsed("JSONObject.GetInt64", SptestRIP_ObjectGetInt64);
    SPTest_MockNativeIfUsed("JSONObject.GetString", SptestRIP_ObjectGetString);
    SPTest_MockNativeIfUsed("JSONObject.IsNull", SptestRIP_ObjectIsNull);
    SPTest_MockNativeIfUsed("JSONObject.HasKey", SptestRIP_ObjectHasKey);
    SPTest_MockNativeIfUsed("JSONObject.Set", SptestRIP_ObjectSetValue);
    SPTest_MockNativeIfUsed("JSONObject.SetBool", SptestRIP_ObjectSetBool);
    SPTest_MockNativeIfUsed("JSONObject.SetFloat", SptestRIP_ObjectSetFloat);
    SPTest_MockNativeIfUsed("JSONObject.SetInt", SptestRIP_ObjectSetInt);
    SPTest_MockNativeIfUsed("JSONObject.SetInt64", SptestRIP_ObjectSetInt64);
    SPTest_MockNativeIfUsed("JSONObject.SetNull", SptestRIP_ObjectSetNull);
    SPTest_MockNativeIfUsed("JSONObject.SetString", SptestRIP_ObjectSetString);
    SPTest_MockNativeIfUsed("JSONObject.Remove", SptestRIP_ObjectRemoveKey);
    SPTest_MockNativeIfUsed("JSONObject.Clear", SptestRIP_ObjectClearKeys);
    SPTest_MockNativeIfUsed("JSONObject.Keys", SptestRIP_ObjectKeys);
    SPTest_MockNativeIfUsed("JSONObjectKeys.ReadKey", SptestRIP_ReadKey);

    SPTest_MockNativeIfUsed("JSONArray.JSONArray", SptestRIP_CreateArray);
    SPTest_MockNativeIfUsed("JSONArray.FromString", SptestRIP_FromString);
    SPTest_MockNativeIfUsed("JSONArray.FromFile", SptestRIP_FromFile);
    SPTest_MockNativeIfUsed("JSONArray.Length.get", SptestRIP_ArrayLength);
    SPTest_MockNativeIfUsed("JSONArray.Get", SptestRIP_ArrayGetValue);
    SPTest_MockNativeIfUsed("JSONArray.GetBool", SptestRIP_ArrayGetBool);
    SPTest_MockNativeIfUsed("JSONArray.GetFloat", SptestRIP_ArrayGetFloat);
    SPTest_MockNativeIfUsed("JSONArray.GetInt", SptestRIP_ArrayGetInt);
    SPTest_MockNativeIfUsed("JSONArray.GetInt64", SptestRIP_ArrayGetInt64);
    SPTest_MockNativeIfUsed("JSONArray.GetString", SptestRIP_ArrayGetString);
    SPTest_MockNativeIfUsed("JSONArray.IsNull", SptestRIP_ArrayIsNull);
    SPTest_MockNativeIfUsed("JSONArray.Set", SptestRIP_ArraySetValue);
    SPTest_MockNativeIfUsed("JSONArray.SetBool", SptestRIP_ArraySetBool);
    SPTest_MockNativeIfUsed("JSONArray.SetFloat", SptestRIP_ArraySetFloat);
    SPTest_MockNativeIfUsed("JSONArray.SetInt", SptestRIP_ArraySetInt);
    SPTest_MockNativeIfUsed("JSONArray.SetInt64", SptestRIP_ArraySetInt64);
    SPTest_MockNativeIfUsed("JSONArray.SetNull", SptestRIP_ArraySetNull);
    SPTest_MockNativeIfUsed("JSONArray.SetString", SptestRIP_ArraySetString);
    SPTest_MockNativeIfUsed("JSONArray.Push", SptestRIP_ArrayPush);
    SPTest_MockNativeIfUsed("JSONArray.PushBool", SptestRIP_ArrayPushBool);
    SPTest_MockNativeIfUsed("JSONArray.PushFloat", SptestRIP_ArrayPushFloat);
    SPTest_MockNativeIfUsed("JSONArray.PushInt", SptestRIP_ArrayPushInt);
    SPTest_MockNativeIfUsed("JSONArray.PushInt64", SptestRIP_ArrayPushInt64);
    SPTest_MockNativeIfUsed("JSONArray.PushNull", SptestRIP_ArrayPushNull);
    SPTest_MockNativeIfUsed("JSONArray.PushString", SptestRIP_ArrayPushString);
    SPTest_MockNativeIfUsed("JSONArray.Remove", SptestRIP_ArrayRemoveIndex);
    SPTest_MockNativeIfUsed("JSONArray.Clear", SptestRIP_ArrayClearItems);

    SPTest_MockNativeIfUsed("HTTPRequest.HTTPRequest", SptestRIP_CreateRequest);
    SPTest_MockNativeIfUsed("HTTPRequest.AppendFormParam", SptestRIP_AppendFormParam);
    SPTest_MockNativeIfUsed("HTTPRequest.AppendQueryParam", SptestRIP_AppendQueryParam);
    SPTest_MockNativeIfUsed("HTTPRequest.SetBasicAuth", SptestRIP_SetBasicAuth);
    SPTest_MockNativeIfUsed("HTTPRequest.SetHeader", SptestRIP_SetRequestHeader);
    SPTest_MockNativeIfUsed("HTTPRequest.Get", SptestRIP_RequestGet);
    SPTest_MockNativeIfUsed("HTTPRequest.Post", SptestRIP_RequestPost);
    SPTest_MockNativeIfUsed("HTTPRequest.Put", SptestRIP_RequestPut);
    SPTest_MockNativeIfUsed("HTTPRequest.Patch", SptestRIP_RequestPatch);
    SPTest_MockNativeIfUsed("HTTPRequest.Delete", SptestRIP_RequestDelete);
    SPTest_MockNativeIfUsed("HTTPRequest.DownloadFile", SptestRIP_RequestDownloadFile);
    SPTest_MockNativeIfUsed("HTTPRequest.UploadFile", SptestRIP_RequestUploadFile);
    SPTest_MockNativeIfUsed("HTTPRequest.PostForm", SptestRIP_RequestPostForm);
    SPTest_MockNativeIfUsed("HTTPRequest.ConnectTimeout.get", SptestRIP_GetConnectTimeout);
    SPTest_MockNativeIfUsed("HTTPRequest.ConnectTimeout.set", SptestRIP_SetConnectTimeout);
    SPTest_MockNativeIfUsed("HTTPRequest.MaxRedirects.get", SptestRIP_GetMaxRedirects);
    SPTest_MockNativeIfUsed("HTTPRequest.MaxRedirects.set", SptestRIP_SetMaxRedirects);
    SPTest_MockNativeIfUsed("HTTPRequest.MaxRecvSpeed.get", SptestRIP_GetMaxRecvSpeed);
    SPTest_MockNativeIfUsed("HTTPRequest.MaxRecvSpeed.set", SptestRIP_SetMaxRecvSpeed);
    SPTest_MockNativeIfUsed("HTTPRequest.MaxSendSpeed.get", SptestRIP_GetMaxSendSpeed);
    SPTest_MockNativeIfUsed("HTTPRequest.MaxSendSpeed.set", SptestRIP_SetMaxSendSpeed);
    SPTest_MockNativeIfUsed("HTTPRequest.Timeout.get", SptestRIP_GetTimeout);
    SPTest_MockNativeIfUsed("HTTPRequest.Timeout.set", SptestRIP_SetTimeout);

    SPTest_MockNativeIfUsed("HTTPResponse.Data.get", SptestRIP_ResponseData);
    SPTest_MockNativeIfUsed("HTTPResponse.Status.get", SptestRIP_ResponseStatus);
    SPTest_MockNativeIfUsed("HTTPResponse.GetHeader", SptestRIP_ResponseGetHeader);

    SPTest_MockNativeIfUsed("HTTPClient.HTTPClient", SptestRIP_CreateClient);
    SPTest_MockNativeIfUsed("HTTPClient.SetHeader", SptestRIP_SetClientHeader);
    SPTest_MockNativeIfUsed("HTTPClient.Get", SptestRIP_ClientGet);
    SPTest_MockNativeIfUsed("HTTPClient.Post", SptestRIP_ClientPost);
    SPTest_MockNativeIfUsed("HTTPClient.Put", SptestRIP_ClientPut);
    SPTest_MockNativeIfUsed("HTTPClient.Patch", SptestRIP_ClientPatch);
    SPTest_MockNativeIfUsed("HTTPClient.Delete", SptestRIP_ClientDelete);
    SPTest_MockNativeIfUsed("HTTPClient.DownloadFile", SptestRIP_ClientDownloadFile);
    SPTest_MockNativeIfUsed("HTTPClient.UploadFile", SptestRIP_ClientUploadFile);
    SPTest_MockNativeIfUsed("HTTPClient.ConnectTimeout.get", SptestRIP_GetClientConnectTimeout);
    SPTest_MockNativeIfUsed("HTTPClient.ConnectTimeout.set", SptestRIP_SetClientConnectTimeout);
    SPTest_MockNativeIfUsed("HTTPClient.FollowLocation.get", SptestRIP_GetClientFollowLocation);
    SPTest_MockNativeIfUsed("HTTPClient.FollowLocation.set", SptestRIP_SetClientFollowLocation);
    SPTest_MockNativeIfUsed("HTTPClient.Timeout.get", SptestRIP_GetClientTimeout);
    SPTest_MockNativeIfUsed("HTTPClient.Timeout.set", SptestRIP_SetClientTimeout);
    SPTest_MockNativeIfUsed("HTTPClient.MaxSendSpeed.get", SptestRIP_GetClientMaxSendSpeed);
    SPTest_MockNativeIfUsed("HTTPClient.MaxSendSpeed.set", SptestRIP_SetClientMaxSendSpeed);
    SPTest_MockNativeIfUsed("HTTPClient.MaxRecvSpeed.get", SptestRIP_GetClientMaxRecvSpeed);
    SPTest_MockNativeIfUsed("HTTPClient.MaxRecvSpeed.set", SptestRIP_SetClientMaxRecvSpeed);
}
