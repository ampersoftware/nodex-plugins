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
 *         CreateEntity("func_smokevolume");
 *         Wait();
 *         AssertEntityDoesntExist("func_smokevolume");
 *     }
 *
 * Run it with `sptest test myplugin_test.sp`. Every test gets a fresh server:
 * BeforePluginStart() runs (if declared), then OnPluginStart, OnMapStart and
 * OnConfigsExecuted, then the test. A failed assertion or a script error ends
 * the test. A test that passes without making a single assertion is reported as
 * risky: it passes with a warning. Call ExpectNoErrors() in a test whose only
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
native void GameConVar(const char[] name, const char[] value);

/**
 * Sets a convar's value, running the plugin's change hooks.
 */
native void SetConVar(const char[] name, const char[] value);

/**
 * Spawns an entity the way the map would, firing OnEntityCreated.
 *
 * @return              Entity index.
 */
native int CreateEntity(const char[] classname);

/**
 * Runs server frames. Timers fire, OnGameFrame runs and entities removed with
 * RemoveEntity disappear at the end of each frame.
 */
native void Wait(int frames = 1);

/**
 * Runs frames until the given seconds of game time have passed.
 */
native void Advance(float seconds);

/**
 * Changes map, running OnMapStart and OnConfigsExecuted.
 */
native void StartMap(const char[] map);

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
native void Assert(bool condition, const char[] message = "", any ...);

/**
 * Fails the test unless actual equals expected.
 */
native void AssertEquals(any expected, any actual, const char[] message = "", any ...);

/**
 * Fails the test unless actual is within tolerance of expected.
 */
native void AssertFloatEquals(float expected, float actual, float tolerance = 0.0001, const char[] message = "", any ...);

/**
 * Fails the test unless the strings are equal.
 */
native void AssertStrEquals(const char[] expected, const char[] actual, const char[] message = "", any ...);

/**
 * Fails the test unless an entity of classname exists.
 */
native void AssertEntityExists(const char[] classname);

/**
 * Fails the test if an entity of classname exists.
 */
native void AssertEntityDoesntExist(const char[] classname);

/**
 * Fails the test unless exactly count entities of classname exist.
 */
native void AssertEntityCount(const char[] classname, int count);

/**
 * Fails the test unless the convar holds value.
 */
native void AssertConVar(const char[] name, const char[] value);

/**
 * Fails the test unless a line the plugin printed or logged contains text.
 * Messages to clients are in the output too, as "[chat #1] text" (chat, hint,
 * center or console, then the client index).
 */
native void AssertOutputContains(const char[] text);

/**
 * Fails the test unless the plugin called SetFailState with a message
 * containing text.
 */
native void AssertFailState(const char[] text = "");

/**
 * Fails the test straight away.
 */
native void Fail(const char[] message, any ...);

/**
 * States that the test checks only that it runs without errors: no failed
 * assertion and no script error, in the test or in the plugin code it runs.
 * Counts as an assertion, so the test is not reported as risky.
 */
native void ExpectNoErrors();

/**
 * Ends the test straight away as skipped, neither passed nor failed. The
 * reason is shown in the output and is formatted like Format.
 */
native void Skip(const char[] reason, any ...);

/**
 * Reports something the user should know about without failing the test, such
 * as a check it could not make. The test passes with a warning. The message is
 * formatted like Format.
 */
native void Warn(const char[] message, any ...);

/* --------------------------------------------------------------- clients -- */

enum ClientKind
{
	ClientKind_Human,     /**< A player on a game client. */
	ClientKind_Bot,       /**< A bot. */
	ClientKind_SourceTV,  /**< The SourceTV relay. */
	ClientKind_Replay     /**< The Replay recorder. */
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
native int ConnectClient(const char[] name, ClientKind kind = ClientKind_Human, int accountId = 0);

/**
 * Disconnects a client, running OnClientDisconnect and OnClientDisconnect_Post.
 */
native void DisconnectClient(int client);

/**
 * Runs a console command as client (0 for the server console), formatted like
 * Format: OnClientCommand, then the command's listeners, then the command the
 * plugin registered. Replies to the console end up in the output.
 */
native void RunCommand(int client, const char[] command, any ...);

/* ------------------------------------------------------------- the game -- */

/**
 * Deals damage to an entity, running its SDKHook_OnTakeDamage hooks (which
 * can change or block it) and its post hooks.
 *
 * @return              Damage dealt after the hooks, 0.0 if a hook blocked it.
 */
native float DamageEntity(int victim, int attacker, float damage, int damageType = 0);

/**
 * Runs the plugin's callbacks on its DHooks detour of a gamedata function, as
 * if the game called the function. Pass the this pointer (an entity index or
 * an address, as gamedata says) and the function's arguments: a float[3] for
 * a vector, a string for a string, a value for anything else.
 *
 * @param returnValue   Set to the return value the callbacks set.
 * @return              MRESReturn of the pre callback (0, MRES_Ignored, without one).
 */
native int CallDetour(const char[] name, any &returnValue, any thisPtr = 0, any ...);

/**
 * Adds an item to the game's item schema: EquipPlayerWeapon puts a weapon
 * whose m_iItemDefinitionIndex is itemDefIndex in this weapon slot.
 */
native void DefineItem(int itemDefIndex, int slot);

/**
 * Points the server at another game root (standing in for addons/sourcemod,
 * where gamedata/ and configs/ are read), relative to the current one. Call
 * it from BeforePluginStart(), for example with a directory that does not
 * exist to test what the plugin does without its config.
 */
native void SetGameRoot(const char[] path);

/**
 * Makes the next GetRandomInt call return value, which must be within that
 * call's bounds. Calls queue up. (SetRandomSeed, SourceMod's own native, makes
 * the random numbers repeatable instead.)
 */
native void ForceRandomInt(int value);

/**
 * Makes the next GetRandomFloat call return value, which must be within that
 * call's bounds. Calls queue up.
 */
native void ForceRandomFloat(float value);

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
native int CountCalls(const char[] text);

/**
 * Fails the test unless a recorded call contains text.
 */
native void AssertCalled(const char[] text);

/**
 * Fails the test if a recorded call contains text.
 */
native void AssertNotCalled(const char[] text);

/**
 * Fails the test unless the entity received the input (with AcceptEntityInput),
 * with value as the SetVariant* value before it. An empty value matches any.
 */
native void AssertEntityInput(int entity, const char[] input, const char[] value = "");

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
 *         MockNative("SteamWorks_GetPublicIP", Fake_SteamWorks_GetPublicIP);
 *         StubNative("SteamWorks_IsConnected", true);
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
native void MockNative(const char[] name, Function fake);

/**
 * Mocks the native like MockNative when the plugin uses it, and does nothing
 * when it does not. Fakes of a whole extension use it, since a plugin calls
 * only some of its natives.
 *
 * @return              Whether the plugin uses the native and it was mocked.
 */
native bool MockNativeIfUsed(const char[] name, Function fake);

/**
 * Registers a library, as a loaded plugin or extension does, so the plugin's
 * LibraryExists finds it. Names are case-sensitive.
 */
native void AddLibrary(const char[] name);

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
 *
 * A fake puts itself in place in a public named __sptest_setup_<name>, which
 * the runner calls before BeforePluginStart. Write fakes of your own the same
 * way: MockNativeIfUsed the natives and AddLibrary the library.
 */

/**
 * Makes the native do nothing but return value. Calls are counted.
 */
native void StubNative(const char[] name, any value = 0);

/**
 * Counts the native's calls while it keeps doing what it does. The native
 * must be implemented, by the server or by MockNative.
 */
native void SpyNative(const char[] name);

/**
 * Returns how many times the plugin called a native the test mocked, stubbed
 * or spied on, since then.
 */
native int NativeCalls(const char[] name);

/**
 * Fails the test unless the native was called times times, or at least once
 * when times is -1. The native must be mocked, stubbed or spied on.
 */
native void AssertNativeCalled(const char[] name, int times = -1);

/**
 * Fails the test if the native was called. It must be mocked, stubbed or
 * spied on.
 */
native void AssertNativeNotCalled(const char[] name);

/**
 * Called before the plugin starts in every test, to register game convars and
 * set up state OnPluginStart depends on.
 */
forward void BeforePluginStart();
