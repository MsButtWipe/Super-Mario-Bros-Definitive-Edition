// Butt Wipe Accounts for Windows games in C++17, 32-bit or 64-bit. No other libraries needed.
// The guide is Docs/BUTT_WIPE_ACCOUNTS.md in Super Mario Bros Definitive Edition.
//
// Every call waits for the server, so call them from your own thread, never from the one that draws the game.
// Each returns "" when it worked, or an error code from the guide, such as "wrong_login" or "offline".
#pragma once
#include <windows.h>
#include <winhttp.h>
#include <bcrypt.h>
#include <wincrypt.h>
#include <cstdlib>
#include <string>
#include <vector>
#pragma comment(lib, "winhttp.lib")
#pragma comment(lib, "bcrypt.lib")
#pragma comment(lib, "crypt32.lib")

namespace buttwipe {

struct Score { std::string username; long long score = 0, time_ms = 0; };

class Client {
public:
    // Keep these two with the game's own saves, and fill them in at the next start to stay signed in.
    std::string username, token;

    // game: "jungle", "fiesta", "rayman2" or another name from the guide.
    explicit Client(std::string game, std::wstring host = L"msbuttwipe.pages.dev",
                    INTERNET_PORT port = INTERNET_DEFAULT_HTTPS_PORT, bool secure = true)
        : game_(std::move(game)), host_(std::move(host)), port_(port), secure_(secure) {}

    bool SignedIn() const { return !token.empty(); }

    // recovery_code has to be shown to the player once. It is the only way back in without the password.
    std::string SignUp(const std::string& name, const std::string& password, std::string& recovery_code) {
        if (!ValidName(name)) return "bad_username";
        return Start("/signup", "{\"username\":\"" + name + "\",\"key\":\"" + Key(name, password) + "\"}", &recovery_code);
    }
    std::string LogIn(const std::string& name, const std::string& password) {
        if (!ValidName(name)) return "bad_username";
        return Start("/login", "{\"username\":\"" + name + "\",\"key\":\"" + Key(name, password) + "\"}", nullptr);
    }
    // Sets a new password. The code only works once, so new_code has to be shown like after signing up.
    std::string Recover(const std::string& name, const std::string& code, const std::string& new_password, std::string& new_code) {
        if (!ValidName(name)) return "bad_username";
        std::string clean;
        for (char c : code) if ((c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) clean += c;
        return Start("/recover", "{\"username\":\"" + name + "\",\"recovery_code\":\"" + clean + "\",\"new_key\":\"" + Key(name, new_password) + "\"}", &new_code);
    }
    // Signs out on this device even when the server can't be reached.
    void LogOut() {
        std::string answer;
        Send(L"POST", "/logout", "", answer);
        username.clear(); token.clear();
    }
    // Deletes the account in every game.
    std::string DeleteAccount(const std::string& password) {
        std::string answer, error = Send(L"POST", "/delete-account", "{\"key\":\"" + Key(username, password) + "\"}", answer);
        if (error.empty()) { username.clear(); token.clear(); }
        return error;
    }

    // revision is 0 when nothing has been saved online yet.
    std::string GetSave(std::vector<unsigned char>& data, long long& revision) {
        std::string answer, error = Send(L"GET", Game("save"), "", answer);
        if (!error.empty()) return error;
        std::string text = Text(answer, "data");
        std::vector<unsigned char> bytes;
        if (!text.empty()) {
            DWORD size = 0;
            if (!CryptStringToBinaryA(text.c_str(), (DWORD)text.size(), CRYPT_STRING_BASE64, nullptr, &size, nullptr, nullptr)) return "damaged_save";
            bytes.resize(size);
            if (!CryptStringToBinaryA(text.c_str(), (DWORD)text.size(), CRYPT_STRING_BASE64, bytes.data(), &size, nullptr, nullptr)) return "damaged_save";
        }
        data = std::move(bytes);
        revision = Number(answer, "revision");
        return "";
    }
    // revision is the one this device last saw, and becomes the new one. "newer_save" means another device
    // saved since: get that save and let the player choose. Up to about 700 KB.
    std::string PutSave(const std::vector<unsigned char>& data, long long& revision) {
        if (data.empty()) return "bad_request";
        DWORD size = 0;
        const DWORD kind = CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF;
        CryptBinaryToStringA(data.data(), (DWORD)data.size(), kind, nullptr, &size);
        std::string text(size, 0), answer;
        if (!CryptBinaryToStringA(data.data(), (DWORD)data.size(), kind, &text[0], &size)) return "bad_request";
        text.resize(size);
        std::string error = Send(L"PUT", Game("save"), "{\"base_revision\":" + std::to_string(revision) + ",\"data\":\"" + text + "\"}", answer);
        if (error.empty()) revision = Number(answer, "revision");
        return error;
    }

    // Higher scores win, then shorter times. The server only keeps the player's best. board: letters, digits, - and _.
    std::string PostScore(const std::string& board, long long score, long long time_ms) {
        if (!ValidBoard(board)) return "bad_request";
        std::string answer;
        return Send(L"POST", Game("scores"), "{\"board\":\"" + board + "\",\"score\":" + std::to_string(score) + ",\"time_ms\":" + std::to_string(time_ms) + "}", answer);
    }
    // The ten best, best first.
    std::string GetScores(const std::string& board, std::vector<Score>& scores) {
        if (!ValidBoard(board)) return "bad_request";
        std::string answer, error = Send(L"GET", Game("scores") + "?board=" + board, "", answer);
        if (!error.empty()) return error;
        scores.clear();
        for (size_t at = answer.find("{\"username\""); at != std::string::npos; at = answer.find("{\"username\"", at + 1)) {
            std::string row = answer.substr(at, answer.find('}', at) - at + 1);
            scores.push_back({Text(row, "username"), Number(row, "score"), Number(row, "time_ms")});
        }
        return "";
    }

    // Adds these (up to 100 at a time), and puts everything the player has unlocked in all. An empty list only asks.
    std::string Achievements(const std::vector<int>& unlocked, std::vector<int>& all) {
        std::string list, answer;
        for (int id : unlocked) list += (list.empty() ? "" : ",") + std::to_string(id);
        std::string error = Send(L"POST", Game("achievements"), "{\"ids\":[" + list + "]}", answer);
        if (!error.empty()) return error;
        all.clear();
        size_t at = answer.find('[');
        while (at != std::string::npos && at + 1 < answer.size() && answer[at] != ']') {
            if (answer[at + 1] >= '0' && answer[at + 1] <= '9') all.push_back(atoi(answer.c_str() + at + 1));
            at = answer.find_first_of(",]", at + 1);
        }
        return "";
    }

private:
    std::string game_;
    std::wstring host_;
    INTERNET_PORT port_;
    bool secure_;

    std::string Game(const char* thing) const { return "/games/" + game_ + "/" + thing; }

    static bool Valid(const std::string& s, size_t low, size_t high) {
        for (char c : s) if (!((c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '-' || c == '_')) return false;
        return s.size() >= low && s.size() <= high;
    }
    static bool ValidName(const std::string& s) { return Valid(s, 3, 16); }
    static bool ValidBoard(const std::string& s) { return Valid(s, 1, 32); }

    // The password never leaves this device, only this slow key made from it. Every game has to make it the same
    // way. "smbde:" looks odd in other games, but changing it would lock out everyone who already has an account.
    static std::string Key(const std::string& name, const std::string& password) {
        std::string salt = "smbde:";
        for (char c : name) salt += c >= 'A' && c <= 'Z' ? char(c + 32) : c;
        BCRYPT_ALG_HANDLE algorithm = nullptr;
        unsigned char key[32] = {};
        if (BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, BCRYPT_ALG_HANDLE_HMAC_FLAG) < 0) return "";
        LONG status = BCryptDeriveKeyPBKDF2(algorithm, (PUCHAR)password.data(), (ULONG)password.size(), (PUCHAR)salt.data(), (ULONG)salt.size(), 100000, key, sizeof key, 0);
        BCryptCloseAlgorithmProvider(algorithm, 0);
        if (status < 0) return "";
        std::string text;
        for (unsigned char b : key) { text += "0123456789abcdef"[b >> 4]; text += "0123456789abcdef"[b & 15]; }
        return text;
    }

    // Enough JSON for this server: its texts never contain quotes or escapes.
    static std::string Text(const std::string& json, const std::string& name) {
        size_t at = json.find("\"" + name + "\":\"");
        if (at == std::string::npos) return "";
        at += name.size() + 4;
        return json.substr(at, json.find('"', at) - at);
    }
    static long long Number(const std::string& json, const std::string& name) {
        size_t at = json.find("\"" + name + "\":");
        return at == std::string::npos ? 0 : _strtoi64(json.c_str() + at + name.size() + 3, nullptr, 10);
    }

    std::string Start(const char* path, const std::string& body, std::string* code) {
        std::string answer, error = Send(L"POST", path, body, answer);
        if (!error.empty()) return error;
        username = Text(answer, "username");
        token = Text(answer, "token");
        if (code) *code = Text(answer, "recovery_code");
        return token.empty() ? "server_error" : "";
    }

    std::string Send(const wchar_t* verb, const std::string& path, const std::string& body, std::string& answer) {
        DWORD status = 0, size = sizeof status;
        bool complete = false;
        std::wstring address = L"/v1" + std::wstring(path.begin(), path.end());
        HINTERNET session = WinHttpOpen(L"DefinitiveEdition", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, nullptr, nullptr, 0), connection = nullptr, request = nullptr;
        if (session) { WinHttpSetTimeouts(session, 5000, 5000, 12000, 12000); connection = WinHttpConnect(session, host_.c_str(), port_, 0); }
        if (connection) request = WinHttpOpenRequest(connection, verb, address.c_str(), nullptr, nullptr, nullptr, secure_ ? WINHTTP_FLAG_SECURE : 0);
        if (request) {
            std::wstring headers = L"Content-Type: application/json\r\n";
            if (SignedIn()) headers += L"Authorization: Bearer " + std::wstring(token.begin(), token.end()) + L"\r\n";
            if (WinHttpSendRequest(request, headers.c_str(), (DWORD)-1, (void*)body.data(), (DWORD)body.size(), (DWORD)body.size(), 0) && WinHttpReceiveResponse(request, nullptr)) {
                WinHttpQueryHeaders(request, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr, &status, &size, nullptr);
                char buffer[8192]; DWORD count = 0;
                while ((complete = WinHttpReadData(request, buffer, sizeof buffer, &count) != 0) && count) answer.append(buffer, count);
            }
        }
        if (request) WinHttpCloseHandle(request);
        if (connection) WinHttpCloseHandle(connection);
        if (session) WinHttpCloseHandle(session);
        if (!status || !complete) return "offline";
        if (status < 300) return "";
        std::string error = Text(answer, "error");
        if (error == "signed_out") { username.clear(); token.clear(); }
        return error.empty() ? "server_error" : error;
    }
};

}
