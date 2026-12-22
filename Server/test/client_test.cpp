// Tests ButtWipeAccounts.h against the local server: client_test.exe <port> <name>. "<name>x" was made by Node before.
#include "../clients/ButtWipeAccounts.h"
#include <cstdio>
int failures = 0;
void Check(const char* what, bool ok) { printf("%s %s\n", ok ? "PASS" : "FAIL", what); failures += !ok; }
int main(int, char** argv) {
    auto make = [&](const char* game) { return buttwipe::Client(game, L"127.0.0.1", (INTERNET_PORT)atoi(argv[1]), false); };
    std::string name = argv[2], code, code2;
    auto jungle = make("jungle"), fiesta = make("fiesta"), rayman2 = make("rayman2");
    Check("logs in to an account made by another game", jungle.LogIn(name + "x", "p\xC3\xA4ssword 123").empty());
    jungle.LogOut();
    Check("signs up", jungle.SignUp(name, "correct horse", code).empty() && code.size() == 23 && jungle.SignedIn());
    Check("refuses a taken name", rayman2.SignUp(name, "correct horse", code2) == "username_taken");
    Check("refuses a bad name", rayman2.LogIn("a\"b", "x") == "bad_username");
    Check("refuses a wrong password", fiesta.LogIn(name, "wrong") == "wrong_login" && !fiesta.SignedIn());
    Check("same account in another game", fiesta.LogIn(name, "correct horse").empty() && fiesta.username == name);
    std::vector<unsigned char> save(300000), got; for (size_t i = 0; i < save.size(); i++) save[i] = (unsigned char)(i * 7);
    long long revision = 9, old = 0, none = 0;
    Check("nothing saved at first", jungle.GetSave(got, revision).empty() && revision == 0 && got.empty());
    Check("saves", jungle.PutSave(save, revision).empty() && revision == 1);
    Check("gets the same bytes back", jungle.GetSave(got, revision).empty() && got == save && revision == 1);
    Check("never overwrites a newer save", jungle.PutSave(save, old) == "newer_save" && old == 0);
    Check("the other game has its own save", fiesta.GetSave(got, none).empty() && none == 0);
    std::vector<buttwipe::Score> scores;
    Check("posts scores", jungle.PostScore("t-1", 90, 40000).empty() && jungle.PostScore("t-1", 80, 1).empty());
    Check("reads the board", jungle.GetScores("t-1", scores).empty() && scores.size() == 1 && scores[0].username == name && scores[0].score == 90 && scores[0].time_ms == 40000);
    std::vector<int> all;
    Check("achievements", jungle.Achievements({3, 12}, all).empty() && jungle.Achievements({1}, all).empty() && all == std::vector<int>({1, 3, 12}));
    Check("no achievements", fiesta.Achievements({}, all).empty() && all.empty());
    Check("recovers", rayman2.Recover(name, code, "new password", code2).empty() && code2 != code);
    Check("other devices are signed out", jungle.GetSave(got, revision) == "signed_out" && !jungle.SignedIn());
    Check("deletes", rayman2.DeleteAccount("new password").empty() && rayman2.LogIn(name, "new password") == "wrong_login");
    Check("offline is told apart", buttwipe::Client("jungle", L"127.0.0.1", 1, false).LogIn(name, "x") == "offline");
    printf("FAILURES: %d\n", failures);
    return failures;
}
