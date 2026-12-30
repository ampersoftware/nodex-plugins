// Copyright (c) 2026 Amper Software S.R.L.

// Chat, and SourceMod's chat commands.

#include "../nodex.sp"
#include "testing.sp"

public void Test_ReportsChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    Say(client, "hello there");

    AssertEvent(1, "chat_message", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"target_type\": \"all\", \"message\": \"hello there\"}");
}

public void Test_ReportsTeamChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);
    ChangeClientTeam(client, 2);

    OnClientSayCommand_Post(client, "say_team", "push left");

    AssertEvent(1, "chat_message", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\", \"team\": \"2\"}, \"target_type\": \"team\", \"target_id\": \"2\", \"message\": \"push left\"}");
}

public void Test_TrimsChat()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    Say(client, "   hello  \n");

    AssertBodyContains(1, "\"message\": \"hello\"}");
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

void AllowCommands()
{
    // basechat is loaded, and everyone is an admin.
    RegConsoleCmd("sm_say", Command_Nothing);
    RegConsoleCmd("sm_csay", Command_Nothing);
    RegConsoleCmd("sm_chat", Command_Nothing);
    RegConsoleCmd("sm_psay", Command_Nothing);
    SPTest_StubNative("CheckCommandAccess", true);
}

public Action Command_Nothing(int client, int args)
{
    return Plugin_Handled;
}

public void Test_ReportsAnAnnouncement()
{
    Configure();
    AllowCommands();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    SPTest_RunCommand(client, "sm_say map vote soon");

    AssertEvent(1, "chat_message", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"target_type\": \"all\", \"message\": \"map vote soon\", \"attributes\": {\"command\": \"sm_say\"}}");
}

public void Test_ReportsAnAnnouncementOfTheServer()
{
    Configure();
    AllowCommands();

    SPTest_RunCommand(0, "sm_say restarting");

    AssertEvent(0, "chat_message", "{\"target_type\": \"all\", \"message\": \"restarting\", \"attributes\": {\"command\": \"sm_say\"}}");
}

public void Test_IgnoresCommandsAPlayerMayNotUse()
{
    Configure();
    AllowCommands();
    SPTest_StubNative("CheckCommandAccess", false);
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    SPTest_RunCommand(client, "sm_say hello");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_ReportsChatShortcutsOnce()
{
    Configure();
    AllowCommands();
    int client = ConnectPlayer("Alice", 1);

    OnClientSayCommand(client, "say", "@everyone");
    Say(client, "@everyone");
    OnClientSayCommand(client, "say", "@@@center");
    OnClientSayCommand(client, "say_team", "@help");
    OnClientSayCommand_Post(client, "say_team", "@help");
    Drain();

    SPTest_AssertEquals(4, RIPExtFake_RequestCount());
    AssertBodyContains(1, "\"target_type\": \"all\", \"message\": \"everyone\", \"attributes\": {\"command\": \"sm_say\"}");
    AssertBodyContains(2, "\"target_type\": \"all\", \"message\": \"center\", \"attributes\": {\"command\": \"sm_csay\"}");
    AssertBodyContains(3, "\"target_type\": \"admins\", \"message\": \"help\", \"attributes\": {\"command\": \"sm_chat\"}");
}

public void Test_LetsPlayersWriteToTheAdminsWhenTheServerDoes()
{
    Configure();
    AllowCommands();
    SPTest_StubNative("CheckCommandAccess", false);
    CreateConVar("sm_chat_mode", "1");
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    OnClientSayCommand(client, "say_team", "@help");

    AssertBodyContains(1, "\"target_type\": \"admins\"");
}

public void Test_ReportsASignInChatWithoutBasechatAsChat()
{
    Configure();
    SPTest_StubNative("CheckCommandAccess", true);
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    OnClientSayCommand(client, "say", "@everyone");
    Say(client, "@everyone");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
    AssertBodyContains(1, "\"target_type\": \"all\", \"message\": \"@everyone\"}");
}

public void Test_ReportsPrivateMessagesByDefault()
{
    Configure();
    AllowCommands();
    int client = ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);
    Drain();

    SPTest_RunCommand(client, "sm_psay Bob please stop");
    Drain();
    OnClientSayCommand(client, "say", "@@Bob thanks");

    AssertEvent(2, "chat_message", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"target_type\": \"player\", \"target_id\": \"76561197960265730\", \"message\": \"please stop\", \"attributes\": {\"command\": \"sm_psay\"}}");
    AssertBodyContains(3, "\"message\": \"thanks\"");
}

public void Test_CutsLongMessagesBetweenCharacters()
{
    char text[16] = "a\xC3\xA9\xC3\xA9b";
    Nodex_LimitCharacters(text, 2);
    SPTest_AssertStrEquals("a\xC3\xA9", text);
}

public void Test_IgnoresPrivateMessagesBasechatWouldNotSend()
{
    Configure();
    AllowCommands();
    SPTest_SetConVar("sm_nodex_private_messages", "1");
    int client = ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);
    Drain();

    SPTest_RunCommand(client, "sm_psay Bob");
    SPTest_RunCommand(client, "sm_psay Nobody hello");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
}

public void Test_LeavesOutTheTeamOfTeamChatWithoutATeam()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    OnClientSayCommand_Post(client, "say_team", "anyone?");

    AssertEvent(1, "chat_message", "{\"player\": {\"id\": \"76561197960265729\", \"name\": \"Alice\"}, \"target_type\": \"team\", \"message\": \"anyone?\"}");
}

public void Test_ReportsCommandsTypedInCapitalsByTheirName()
{
    Configure();
    AllowCommands();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    SPTest_RunCommand(client, "SM_SAY hello");

    AssertBodyContains(-1, "\"message\": \"hello\", \"attributes\": {\"command\": \"sm_say\"}");
}

public void Test_IgnoresCommandsWithoutAMessage()
{
    Configure();
    AllowCommands();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    SPTest_RunCommand(client, "sm_say");
    OnClientSayCommand(client, "say", "@");

    SPTest_AssertEquals(1, RIPExtFake_RequestCount());
}

public void Test_SendsNoMoreThanTheLongestMessageTheAgentTakes()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Respond(204);

    char text[NODEX_MAX_MESSAGE_CHARACTERS + 11];
    for (int i = 0; i < sizeof(text) - 1; i++)
    {
        text[i] = 'a';
    }
    Say(client, text);

    JSONObject body    = view_as<JSONObject>(RIPExtFake_GetRequestData(1));
    JSONObject payload = view_as<JSONObject>(body.Get("payload"));
    char       message[1024];
    payload.GetString("message", message, sizeof(message));
    delete payload;
    delete body;
    SPTest_AssertEquals(NODEX_MAX_MESSAGE_CHARACTERS, strlen(message));
}

public void Test_ReportsNoPrivateMessagesWhenTurnedOff()
{
    Configure();
    AllowCommands();
    SPTest_SetConVar("sm_nodex_private_messages", "0");
    int client = ConnectPlayer("Alice", 1);
    ConnectPlayer("Bob", 2);
    Drain();

    SPTest_RunCommand(client, "sm_psay Bob secret");
    OnClientSayCommand(client, "say", "@@Bob secret");
    Say(client, "@@Bob secret");

    SPTest_AssertEquals(2, RIPExtFake_RequestCount());
}

public void Test_ReportsChatAfterAShortcut()
{
    Configure();
    AllowCommands();
    int client = ConnectPlayer("Alice", 1);

    // basechat stops the first message, so only the second one gets to OnClientSayCommand_Post.
    OnClientSayCommand(client, "say", "@everyone");
    OnClientSayCommand(client, "say", "hello");
    Say(client, "hello");
    Drain();

    SPTest_AssertEquals(3, RIPExtFake_RequestCount());
    AssertBodyContains(2, "\"target_type\": \"all\", \"message\": \"hello\"}");
}
