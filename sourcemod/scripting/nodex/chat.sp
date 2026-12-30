// Copyright (c) 2026 Amper Software S.R.L.

/**
 * Chat: what players write with say and say_team, and what SourceMod's basechat plugin adds, by command (sm_say) or by
 * its shortcuts in chat (@text).
 */

#if defined _nodex_chat_included
    #endinput
#endif
#define _nodex_chat_included

// The longest message the agent takes, in characters.
#define NODEX_MAX_MESSAGE_CHARACTERS 512

ConVar g_cvPrivateMessages;

// Whether the message being handled was already reported as a basechat shortcut.
bool   g_bShortcutReported;

void Nodex_ChatStart()
{
    g_cvPrivateMessages = CreateConVar("sm_nodex_private_messages", "1", "Whether messages between two players (sm_psay) are sent to the Nodex agent.", _, true, 0.0, true, 1.0);

    // Messages everyone, the admins or one player can read. All of them take the message as their last argument.
    static const char commands[][] = {
        "sm_say",
        "sm_csay",
        "sm_hsay",
        "sm_dsay",
        "sm_tsay",
        "sm_msay",
        "sm_chat",
        "sm_psay"
    };

    for (int i = 0; i < sizeof(commands); i++)
    {
        AddCommandListener(Nodex_OnChatCommand, commands[i]);
    }

    Nodex_Produce("chat_message");
}

/**
 * basechat handles its shortcuts here and stops the message, so OnClientSayCommand_Post never sees them. This forward
 * runs in every plugin, also when another one stops the message.
 */
public Action OnClientSayCommand(int client, const char[] command, const char[] sArgs)
{
    g_bShortcutReported = false;

    if (sArgs[0] != '@' || !Nodex_IsReported(client))
    {
        return Plugin_Continue;
    }

    // In chat, one, two and three signs are three different commands. In team chat there is only one.
    char shortcut[16] = "sm_say";
    int  start        = 1;
    if (!StrEqual(command, "say", false))
    {
        shortcut = "sm_chat";
    }
    else if (sArgs[1] == '@')
    {
        start    = sArgs[2] == '@' ? 3 : 2;
        shortcut = start == 3 ? "sm_csay" : "sm_psay";
    }

    if (CommandExists(shortcut) && Nodex_CanUseShortcut(client, shortcut))
    {
        Nodex_ReportCommandChat(client, shortcut, sArgs[start]);
        g_bShortcutReported = true;
    }

    return Plugin_Continue;
}

/**
 * Whether client may use the shortcut of command. With sm_chat_mode, everyone may write to the admins by shortcut.
 */
bool Nodex_CanUseShortcut(int client, const char[] command)
{
    if (Nodex_CanUse(client, command))
    {
        return true;
    }

    ConVar open = FindConVar("sm_chat_mode");
    return StrEqual(command, "sm_chat") && open != null && open.BoolValue;
}

public void OnClientSayCommand_Post(int client, const char[] command, const char[] sArgs)
{
    if (!Nodex_IsReported(client) || g_bShortcutReported)
    {
        return;
    }

    // Silent chat triggers are hidden from the other players, so they are not chat.
    if (sArgs[0] == '/' && IsChatTrigger())
    {
        return;
    }

    if (StrEqual(command, "say", false))
    {
        Nodex_SendChat(client, "all", "", sArgs, "");
        return;
    }

    char team[16];
    if (GetClientTeam(client) != 0)
    {
        IntToString(GetClientTeam(client), team, sizeof(team));
    }
    Nodex_SendChat(client, "team", team, sArgs, "");
}

public Action Nodex_OnChatCommand(int client, const char[] command, int argc)
{
    // A listener also runs for players who may not use the command.
    if (argc < 1 || !CommandExists(command) || (client != 0 && (!Nodex_IsReported(client) || !Nodex_CanUse(client, command))))
    {
        return Plugin_Continue;
    }

    char text[2048];
    GetCmdArgString(text, sizeof(text));

    // The listener is given the command as it was typed.
    char name[16];
    strcopy(name, sizeof(name), command);
    for (int i = 0; name[i] != '\0'; i++)
    {
        name[i] = CharToLower(name[i]);
    }

    Nodex_ReportCommandChat(client, name, text);
    return Plugin_Continue;
}

bool Nodex_CanUse(int client, const char[] command)
{
    return CheckCommandAccess(client, command, ADMFLAG_CHAT);
}

/**
 * Reports text written with one of basechat's commands. client is 0 for the server console.
 */
void Nodex_ReportCommandChat(int client, const char[] command, const char[] text)
{
    if (StrEqual(command, "sm_chat"))
    {
        Nodex_SendChat(client, "admins", "", text, command);
        return;
    }

    if (!StrEqual(command, "sm_psay"))
    {
        Nodex_SendChat(client, "all", "", text, command);
        return;
    }

    // Players do not expect others to read these, so the server's owner can turn them off.
    if (!g_cvPrivateMessages.BoolValue)
    {
        return;
    }

    char pattern[64];
    int  message = BreakString(text, pattern, sizeof(pattern));
    if (message == -1)
    {
        return;
    }

    // As basechat finds the recipient. It sends nothing when this is not exactly one person.
    int  targets[1];
    char targetName[MAX_TARGET_LENGTH];
    bool isTranslation;
    int  found = ProcessTargetString(pattern, client, targets, sizeof(targets), COMMAND_FILTER_NO_MULTI | COMMAND_FILTER_NO_BOTS | COMMAND_FILTER_NO_IMMUNITY, targetName, sizeof(targetName), isTranslation);
    if (found != 1)
    {
        return;
    }

    char targetId[MAX_ID_LENGTH];
    Nodex_GetPlayerId(targets[0], targetId, sizeof(targetId));
    Nodex_SendChat(client, "player", targetId, text[message], command);
}

/**
 * Reports a message, unless it is blank. targetId and command can be empty.
 */
void Nodex_SendChat(int client, const char[] targetType, const char[] targetId, const char[] text, const char[] command)
{
    char message[2048];
    strcopy(message, sizeof(message), text);
    if (TrimString(message) == 0)
    {
        return;
    }
    Nodex_LimitCharacters(message, NODEX_MAX_MESSAGE_CHARACTERS);

    JSONObject payload = new JSONObject();

    // A message without a player is the server's own.
    if (client != 0)
    {
        Nodex_SetOwned(payload, "player", Nodex_PlayerActor(client, false));
    }

    payload.SetString("target_type", targetType);
    if (targetId[0] != '\0')
    {
        payload.SetString("target_id", targetId);
    }
    payload.SetString("message", message);

    if (command[0] != '\0')
    {
        JSONObject attributes = new JSONObject();
        attributes.SetString("command", command);
        Nodex_SetOwned(payload, "attributes", attributes);
    }

    Nodex_SendEvent("chat_message", payload);
}

/**
 * Cuts text after limit characters, never inside one that takes several bytes.
 */
void Nodex_LimitCharacters(char[] text, int limit)
{
    int characters;
    for (int i = 0; text[i] != '\0'; i++)
    {
        // Every byte but the continuations of a UTF-8 character starts a new one.
        if ((text[i] & 0xC0) != 0x80 && ++characters > limit)
        {
            text[i] = '\0';
            return;
        }
    }
}
