#include <RemoteCommunicationKit/rcp.h>
#include <cstdio>
#include <cstring>
#include <memory>

// Called only by the local MPD worker. Reuse connections for this playback,
// without sharing credentials or cookies with the account API.
namespace {
struct Session {
    Rcp_Session* value;
    Session() {
        uint32_t error = 0;
        value = HMS_Rcp_CreateSession(nullptr, &error);
    }
    ~Session() { if (value) HMS_Rcp_CloseSession(&value); }
};
}

extern "C" bool lili_cdn(const char*);
static uint64_t Fetch(const char* url, const char* agent, const char* referer,
                      uint64_t first, uint8_t* output, size_t length, int redirects) {
    static thread_local Session session;
    if (!session.value || !length) return 0;
    Rcp_Configuration config{};
    config.transferConfiguration.autoRedirect = false;
    config.transferConfiguration.timeout = {2000, 3000};
    auto headers = std::unique_ptr<Rcp_Headers, decltype(&HMS_Rcp_DestroyHeaders)>(
        HMS_Rcp_CreateHeaders(), HMS_Rcp_DestroyHeaders);
    auto request = std::unique_ptr<Rcp_Request, decltype(&HMS_Rcp_DestroyRequest)>(
        HMS_Rcp_CreateRequest(url), HMS_Rcp_DestroyRequest);
    char range[80];
    snprintf(range, sizeof(range), "bytes=%llu-%llu", (unsigned long long)first,
             (unsigned long long)(first + length - 1));
    if (!headers || !request || HMS_Rcp_SetHeaderValue(headers.get(), "Range", range) ||
        HMS_Rcp_SetHeaderValue(headers.get(), "Referer", referer) ||
        HMS_Rcp_SetHeaderValue(headers.get(), "User-Agent", agent)) return 0;
    request->headers = headers.get();
    request->configuration = &config;
    uint32_t error = 0;
    auto* response = HMS_Rcp_FetchSync(session.value, request.get(), &error);
    request->headers = nullptr;
    request->configuration = nullptr;
    if (!response) return 0;
    auto guard = std::unique_ptr<Rcp_Response, void(*)(Rcp_Response*)>(response, response->destroyResponse);
    if (redirects > 0 && response->headers && (response->statusCode == 302 || response->statusCode == 307)) {
        auto* next = HMS_Rcp_GetHeaderValue(response->headers, "location");
        if (!next) next = HMS_Rcp_GetHeaderValue(response->headers, "Location");
        if (next && lili_cdn(next->value)) {
            return Fetch(next->value, agent, referer, first, output, length, redirects - 1);
        }
    }
    if (response->statusCode != 206 || !response->headers || !response->body.buffer) return 0;
    auto* value = HMS_Rcp_GetHeaderValue(response->headers, "content-range");
    if (!value) value = HMS_Rcp_GetHeaderValue(response->headers, "Content-Range");
    unsigned long long start, end, total;
    if (!value || !value->value ||
        sscanf(value->value, "bytes %llu-%llu/%llu", &start, &end, &total) != 3 ||
        start != first || end < start || end >= total || end - start >= length ||
        end - start + 1 != response->body.length ||
        (response->body.length < length && end + 1 != total)) return 0;
    memcpy(output, response->body.buffer, response->body.length);
    return total;
}

extern "C" uint64_t lili_range(const char* url, const char* agent, const char* referer,
                               uint64_t first, uint8_t* output, size_t length) {
    return Fetch(url, agent, referer, first, output, length, 2);
}
