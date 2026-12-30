// Copyright (c) 2026 Amper Software S.R.L.

// The count of a map's rounds.

#include "../nodex.sp"
#include "testing.sp"

public void Test_RestoresTheRoundAfterAReload()
{
    Nodex_RoundsStart();
    Nodex_StartRound();
    Nodex_StartRound();

    Reload();

    SPTest_AssertEquals(2, Nodex_CurrentRound());
}

public void Test_LeavesRoundsOutAfterALongReload()
{
    Nodex_RoundsStart();
    Nodex_StartRound();
    Nodex_RoundsSave();
    SPTest_Advance(10.0);
    LoadLate();

    Configure();
    Nodex_StartRound();

    SPTest_AssertEquals(0, Nodex_CurrentRound());
    SPTest_AssertEquals(0, CountEvents("round_started"));

    SPTest_StartMap("ctf_2fort");
    Nodex_StartRound();
    SPTest_AssertEquals(1, Nodex_CurrentRound(), "counted again on the next map");
}

public void Test_DoesNotRestoreTheRoundOfAnotherMap()
{
    Nodex_RoundsStart();
    Nodex_StartRound();
    Nodex_RoundsSave();
    SPTest_SetConVar("sm_nodex_saved_round", "1735689600 3 1 cp_other");
    LoadLate();

    SPTest_AssertEquals(0, Nodex_CurrentRound());
}

public void Test_CarriesTheRoundFromItsStartToItsEnd()
{
    Configure();
    int client = ConnectPlayer("Alice", 1);
    Nodex_StartRound();
    Nodex_EndRound(2, "won");
    Say(client, "gg");
    Drain();

    AssertEvent(1, "round_started", "{\"round\": 1}");
    AssertBodyContains(1, "\"context\": {\"map\": \"itemtest\", \"round\": 1}");
    AssertEvent(2, "round_ended", "{\"round\": 1, \"winner\": \"2\", \"reason\": \"won\"}");
    AssertBodyContains(2, "\"context\": {\"map\": \"itemtest\", \"round\": 1}");
    AssertBodyContains(3, "\"context\": {\"map\": \"itemtest\"}");
}

public void Test_CountsRoundsFromOneOnEveryMap()
{
    Nodex_StartRound();
    Nodex_EndRound(0, "");
    Nodex_StartRound();
    SPTest_AssertEquals(2, Nodex_CurrentRound());

    SPTest_StartMap("ctf_2fort");
    SPTest_AssertEquals(0, Nodex_CurrentRound());
    Nodex_StartRound();
    SPTest_AssertEquals(1, Nodex_CurrentRound());
}

public void Test_SavesNoRoundItDoesNotKnow()
{
    Nodex_RoundsStart();
    g_bRoundsKnown = false;
    Nodex_RoundsSave();

    SPTest_AssertConVar("sm_nodex_saved_round", "");
}

public void Test_RestoresThatNoRoundWasBeingPlayed()
{
    Nodex_RoundsStart();
    Nodex_StartRound();
    Nodex_EndRound(2, "won");

    Reload();

    SPTest_AssertEquals(0, Nodex_CurrentRound());
    Nodex_StartRound();
    SPTest_AssertEquals(2, Nodex_CurrentRound(), "the count goes on");
}

public void Test_UsesASavedRoundOnlyOnce()
{
    Nodex_RoundsStart();
    Nodex_StartRound();
    Reload();

    SPTest_AssertConVar("sm_nodex_saved_round", "");
}

public void Test_IgnoresASavedRoundItCannotRead()
{
    Nodex_RoundsStart();
    SPTest_SetConVar("sm_nodex_saved_round", "1735689600 3");
    LoadLate();

    SPTest_AssertEquals(0, Nodex_CurrentRound());
    SPTest_Assert(!g_bRoundsKnown, "the count is not known");
}

public void Test_EndsARoundOnlyOnce()
{
    Configure();
    Nodex_StartRound();
    Nodex_EndRound(2, "won", new JSONObject(), new JSONObject());
    Nodex_EndRound(3, "won", new JSONObject(), new JSONObject());
    Drain();

    SPTest_AssertEquals(1, CountEvents("round_ended"));
}

public void Test_EndsAnOpenRoundWhenAnotherStarts()
{
    Configure();
    Nodex_StartRound();
    Nodex_StartRound();
    Drain();

    AssertEvent(1, "round_ended", "{\"round\": 1, \"reason\": \"restarted\"}");
    AssertEvent(2, "round_started", "{\"round\": 2}");
}
