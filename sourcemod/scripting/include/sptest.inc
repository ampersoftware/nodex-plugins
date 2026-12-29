/**
 * sptest: write SourceMod plugin tests in SourcePawn.
 *
 * A test file includes the plugin's source and this file, then declares a
 * public function per test whose name starts with "Test_":
 *
 *     #include "myplugin.sp"
 *     #include <sptest>
 *
 *     public void Test_RemovesSmokeVolumes()
 *     {
 *         SPTest_CreateEntity("func_smokevolume");
 *         SPTest_Wait();
 *         SPTest_AssertEntityDoesntExist("func_smokevolume");
 *     }
 *
 * Run it with `sptest test myplugin_test.sp`. Every test gets a fresh server:
 * BeforePluginStart() runs (if declared), then OnPluginStart, OnMapStart and
 * OnConfigsExecuted, then the test. A failed assertion or a script error ends
 * the test. A test that passes without making a single assertion is reported as
 * risky: it passes with a warning. Call SPTest_ExpectNoErrors() in a test whose only
 * check is that nothing goes wrong.
 *
 * These natives are provided by the sptest runner; the plugin never sees them
 * on a real server.
 */

#if defined _sptest_included
    #endinput
#endif
#define _sptest_included

/* ---------------------------------------------------------------- server -- */

/**
 * Registers a convar the game defines (such as tf_bot_quota), so the plugin's
 * FindConVar finds it. Call it from BeforePluginStart().
 */
native void SPTest_GameConVar(const char[] name, const char[] value);

/**
 * Sets a convar's value, running the plugin's change hooks.
 */
native void SPTest_SetConVar(const char[] name, const char[] value);

/**
 * Spawns an entity the way the map would, firing OnEntityCreated.
 *
 * @return              Entity index.
 */
native int  SPTest_CreateEntity(const char[] classname);

/**
 * Runs server frames. Timers fire, OnGameFrame runs and entities removed with
 * RemoveEntity disappear at the end of each frame.
 */
native void SPTest_Wait(int frames = 1);

/**
 * Runs frames until the given seconds of game time have passed.
 */
native void SPTest_Advance(float seconds);

/**
 * Changes map, running OnMapStart and OnConfigsExecuted.
 */
native void SPTest_StartMap(const char[] map);

/*
 * Game events are fired with SourceMod's own API, which runs the plugin's
 * hooks straight away:
 *
 *     Event event = CreateEvent("player_death");
 *     event.SetInt("userid", 2);
 *     event.Fire();
 */

/* ------------------------------------------------------------ assertions -- */

/**
 * Fails the test unless condition is true. The message is formatted like Format.
 */
native void SPTest_Assert(bool condition, const char[] message = "", any...);

/**
 * Fails the test unless actual equals expected.
 */
native void SPTest_AssertEquals(any expected, any actual, const char[] message = "", any...);

/**
 * Fails the test unless actual is within tolerance of expected.
 */
native void SPTest_AssertFloatEquals(float expected, float actual, float tolerance = 0.0001, const char[] message = "", any...);

/**
 * Fails the test unless the strings are equal.
 */
native void SPTest_AssertStrEquals(const char[] expected, const char[] actual, const char[] message = "", any...);

/**
 * Fails the test unless an entity of classname exists.
 */
native void SPTest_AssertEntityExists(const char[] classname);

/**
 * Fails the test if an entity of classname exists.
 */
native void SPTest_AssertEntityDoesntExist(const char[] classname);

/**
 * Fails the test unless exactly count entities of classname exist.
 */
native void SPTest_AssertEntityCount(const char[] classname, int count);

/**
 * Fails the test unless the convar holds value.
 */
native void SPTest_AssertConVar(const char[] name, const char[] value);

/**
 * Fails the test unless a line the plugin printed to the server console or
 * logged contains text. Messages to clients are not output: assert them with
 * SPTest_AssertMessage.
 */
native void SPTest_AssertOutputContains(const char[] text);

enum MessageDest
{
    MessageDest_Chat,    /**< PrintToChat, or a reply to a command run from a chat trigger. */
    MessageDest_Console, /**< PrintToConsole, or a reply to a command run from the client's console. */
    MessageDest_Center,  /**< PrintCenterText. */
    MessageDest_Hint,    /**< PrintHintText. */
    MessageDest_Hud      /**< ShowHudText, ShowSyncHudText; ClearSyncHud shows an empty one. */
};

/**
 * Fails the test unless the plugin sent client a message on dest that
 * contains text. Replies to the server console (client 0) are output, not
 * messages: assert them with SPTest_AssertOutputContains.
 */
native void SPTest_AssertMessage(int client, MessageDest dest, const char[] text);

/**
 * Fails the test if the plugin sent client a message on dest that contains
 * text, or any message on dest when text is "".
 */
native void SPTest_AssertNoMessage(int client, MessageDest dest, const char[] text = "");

/**
 * Fails the test unless the plugin called SetFailState with a message
 * containing text.
 */
native void SPTest_AssertFailState(const char[] text = "");

/**
 * Fails the test straight away.
 */
native void SPTest_Fail(const char[] message, any...);

/**
 * States that the test checks only that it runs without errors: no failed
 * assertion and no script error, in the test or in the plugin code it runs.
 * Counts as an assertion, so the test is not reported as risky.
 */
native void SPTest_ExpectNoErrors();

/**
 * Ends the test straight away as skipped, neither passed nor failed. The
 * reason is shown in the output and is formatted like Format.
 */
native void SPTest_Skip(const char[] reason, any...);

/**
 * Reports something the user should know about without failing the test, such
 * as a check it could not make. The test passes with a warning. The message is
 * formatted like Format.
 */
native void SPTest_Warn(const char[] message, any...);

/* --------------------------------------------------------------- clients -- */

enum ClientKind
{
    ClientKind_Human,    /**< A player on a game client. */
    ClientKind_Bot,      /**< A bot. */
    ClientKind_SourceTV, /**< The SourceTV relay. */
    ClientKind_Replay    /**< The Replay recorder. */
};

/**
 * Connects a client to the lowest free slot and puts it in game:
 * OnClientConnect, OnClientConnected, OnClientPutInServer, OnClientAuthorized
 * and OnClientPostAdminCheck run. It joins on no team, as no class and dead;
 * use ChangeClientTeam, TF2_SetPlayerClass and TF2_RespawnPlayer to set it up.
 * A human with accountId 0 gets an account ID made from its userid; fake
 * clients have none. Fails the test if OnClientConnect rejects the client.
 *
 * @return              Client index.
 */
native int   SPTest_ConnectClient(const char[] name, ClientKind kind = ClientKind_Human, int accountId = 0);

/**
 * Disconnects a client, running OnClientDisconnect and OnClientDisconnect_Post.
 */
native void  SPTest_DisconnectClient(int client);

/**
 * Sets a convar on the client's own game, such as cl_language or rate.
 * QueryClientConVar answers with it on the next frame, GetClientInfo reads
 * it and GetClientDataRate reads "rate". A convar never set is not found.
 */
native void  SPTest_SetClientConVar(int client, const char[] name, const char[] value);

/**
 * Sets the address the client connects from, "a.b.c.d:port", which
 * GetClientIP reads. Humans connect from "192.0.2.<index>:27005" and fake
 * clients from "127.0.0.1" until it is set.
 */
native void  SPTest_SetClientIP(int client, const char[] ip);

/**
 * Sets the client's admin flags, ADMFLAG_* bits. Clients connect with none,
 * so admin commands refuse them until this gives them the flags they need
 * (or ADMFLAG_ROOT). GetUserFlagBits reads them, CheckCommandAccess checks
 * them and GetUserAdmin returns a valid AdminId for a client with any.
 */
native void  SPTest_SetClientFlags(int client, int flags);

/**
 * Runs a console command as client (0 for the server console), formatted like
 * Format: OnClientCommand, then the command's listeners, then the command the
 * plugin registered. Replies to the console end up in the output.
 */
native void  SPTest_RunCommand(int client, const char[] command, any...);

/* ------------------------------------------------------------- the game -- */

/**
 * Deals damage to an entity, running its SDKHook_OnTakeDamage hooks (which
 * can change or block it) and its post hooks.
 *
 * @return              Damage dealt after the hooks, 0.0 if a hook blocked it.
 */
native float SPTest_DamageEntity(int victim, int attacker, float damage, int damageType = 0);

/**
 * Sets an entity's server class, such as CObjectSentrygun, which
 * GetEntityNetClass gives. Entities have none until it is set, and
 * GetEntityNetClass fails for them.
 */
native void  SPTest_SetEntityNetClass(int entity, const char[] netClass);

/**
 * Runs the plugin's callbacks on its DHooks detour of a gamedata function, as
 * if the game called the function. Pass the this pointer (an entity index or
 * an address, as gamedata says) and the function's arguments: a float[3] for
 * a vector, a string for a string, a value for anything else.
 *
 * @param returnValue   Set to the return value the callbacks set.
 * @return              MRESReturn of the pre callback (0, MRES_Ignored, without one).
 */
native int   SPTest_CallDetour(const char[] name, any &returnValue, any thisPtr = 0, any...);

/**
 * Adds an item to the game's item schema: EquipPlayerWeapon puts a weapon
 * whose m_iItemDefinitionIndex is itemDefIndex in this weapon slot.
 */
native void  SPTest_DefineItem(int itemDefIndex, int slot);

/**
 * Points the server at another game root (standing in for addons/sourcemod,
 * where gamedata/ and configs/ are read), relative to the current one. Call
 * it from BeforePluginStart(), for example with a directory that does not
 * exist to test what the plugin does without its config.
 */
native void  SPTest_SetGameRoot(const char[] path);

/**
 * Makes the next GetRandomInt call return value, which must be within that
 * call's bounds. Calls queue up. (SetRandomSeed, SourceMod's own native, makes
 * the random numbers repeatable instead.)
 */
native void  SPTest_ForceRandomInt(int value);

/**
 * Makes the next GetRandomFloat call return value, which must be within that
 * call's bounds. Calls queue up.
 */
native void  SPTest_ForceRandomFloat(float value);

/* ------------------------------------------------------- what it did -- */

/*
 * Calls to natives whose effect lives outside the fake server (SDKCall,
 * ClientCommand, ChangeClientTeam, KickClient, EquipPlayerWeapon,
 * TF2_RespawnPlayer, ...) are recorded as text, such as `TF2_RespawnPlayer(3)`
 * or `ChangeClientTeam(1, 2)`, for these to search. Natives of extensions the
 * server does not model are counted with the test doubles below instead.
 */

/**
 * Returns how many recorded calls contain text.
 */
native int   SPTest_CountCalls(const char[] text);

/**
 * Fails the test unless a recorded call contains text.
 */
native void  SPTest_AssertCalled(const char[] text);

/**
 * Fails the test if a recorded call contains text.
 */
native void  SPTest_AssertNotCalled(const char[] text);

/**
 * Fails the test unless the entity received the input (with AcceptEntityInput),
 * with value as the SetVariant* value before it. An empty value matches any.
 */
native void  SPTest_AssertEntityInput(int entity, const char[] input, const char[] value = "");

/* ------------------------------------------------------ test doubles -- */

/*
 * The fake server implements SourceMod's core natives. Natives of extensions
 * and other plugins (SteamWorks, Connect, a library plugin's API) are left
 * unbound, and calling one fails the test naming it. Stand in for them here,
 * from BeforePluginStart() when OnPluginStart already calls them:
 *
 *     int Fake_SteamWorks_GetPublicIP(int ipaddr[4])
 *     {
 *         ipaddr = {127, 0, 0, 1};
 *         return true;
 *     }
 *
 *     public void BeforePluginStart()
 *     {
 *         SPTest_MockNative("SteamWorks_GetPublicIP", Fake_SteamWorks_GetPublicIP);
 *         SPTest_StubNative("SteamWorks_IsConnected", true);
 *     }
 *
 * They work on natives the server does implement too, and last for the test.
 * The name must be a native the plugin uses, so a misspelt one fails the test.
 */

/**
 * Makes the native call fake instead. Declare fake with the native's
 * parameters and return type: it is passed the arguments the native got, so
 * it reads strings and arrays and writes by-reference arguments as the native
 * would, and what it returns is what the native returns. Calls are counted.
 */
native void  SPTest_MockNative(const char[] name, Function fake);

/**
 * Mocks the native like SPTest_MockNative when the plugin uses it, and does nothing
 * when it does not. Fakes of a whole extension use it, since a plugin calls
 * only some of its natives.
 *
 * @return              Whether the plugin uses the native and it was mocked.
 */
native bool  SPTest_MockNativeIfUsed(const char[] name, Function fake);

/**
 * Registers a library, as a loaded plugin or extension does, so the plugin's
 * LibraryExists finds it. Names are case-sensitive.
 */
native void  SPTest_AddLibrary(const char[] name);

/*
 * Fakes of common third-party extensions and plugins ship with sptest. Include
 * one in the test file after the plugin; the plugin itself still compiles
 * against the real include, which the fake includes too:
 *
 *     #include "myplugin.sp"
 *     #include <sptest>
 *     #include <sptest/tf2attributes>   // TF2 Attributes
 *     #include <sptest/tf_econ_data>    // TF Econ Data
 *     #include <sptest/tf2items>        // TF2Items
 *     #include <sptest/ripext>          // REST in Pawn (JSON and HTTP)
 *     #include <sptest/socket>          // Socket (TCP and UDP)
 *
 * A fake puts itself in place in a public named __sptest_setup_<name>, which
 * the runner calls before BeforePluginStart. Write fakes of your own the same
 * way: SPTest_MockNativeIfUsed the natives and SPTest_AddLibrary the library.
 */

/**
 * Makes the native do nothing but return value. Calls are counted.
 */
native void  SPTest_StubNative(const char[] name, any value = 0);

/**
 * Counts the native's calls while it keeps doing what it does. The native
 * must be implemented, by the server or by SPTest_MockNative.
 */
native void  SPTest_SpyNative(const char[] name);

/**
 * Returns how many times the plugin called a native the test mocked, stubbed
 * or spied on, since then.
 */
native int   SPTest_NativeCalls(const char[] name);

/**
 * Fails the test unless the native was called times times, or at least once
 * when times is -1. The native must be mocked, stubbed or spied on.
 */
native void  SPTest_AssertNativeCalled(const char[] name, int times = -1);

/**
 * Fails the test if the native was called. It must be mocked, stubbed or
 * spied on.
 */
native void  SPTest_AssertNativeNotCalled(const char[] name);

/**
 * Called before the plugin starts in every test, to register game convars and
 * set up state OnPluginStart depends on.
 */
forward void BeforePluginStart();
