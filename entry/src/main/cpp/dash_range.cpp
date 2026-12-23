#include <RemoteCommunicationKit/rcp.h>
#include <cstdio>
#include <cstring>
#include <memory>

// Called only by the per-track worker. Reuse connections for this playback,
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

// Keep this layout in sync with RangeReport in relay_stats.rs.
struct RangeReport {
    uint64_t first, last, received;
    uint32_t status, error;
    double startTransferRaw;
    char etag[128];
};
static_assert(sizeof(RangeReport) == 168);
extern "C" bool lili_cdn(const char*);
static uint64_t Fetch(const char* url, const char* agent, const char* referer,
                      uint64_t first, uint8_t* output, size_t length, int redirects, RangeReport& report) {
    report = {};
    report.startTransferRaw = -1;
    static thread_local Session session;
    if (!session.value || !length) return 0;
    Rcp_Configuration config{};
    config.tracingConfiguration.collectTimeInfo = true;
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
    report.error = error;
    if (!response) return 0;
    report.startTransferRaw = response->timeInfo ? response->timeInfo->startTransferTime : -1;
    report.status = response->statusCode;
    report.received = response->body.length;
    auto guard = std::unique_ptr<Rcp_Response, void(*)(Rcp_Response*)>(response, response->destroyResponse);
    if (redirects > 0 && response->headers && (response->statusCode == 302 || response->statusCode == 307)) {
        auto* next = HMS_Rcp_GetHeaderValue(response->headers, "location");
        if (!next) next = HMS_Rcp_GetHeaderValue(response->headers, "Location");
        if (next && lili_cdn(next->value)) {
            return Fetch(next->value, agent, referer, first, output, length, redirects - 1, report);
        }
    }
    if (error || response->statusCode != 206 || !response->headers || !response->body.buffer) return 0;
    auto* value = HMS_Rcp_GetHeaderValue(response->headers, "content-range");
    if (!value) value = HMS_Rcp_GetHeaderValue(response->headers, "Content-Range");
    unsigned long long start, end, total;
    char trailing;
    if (!value || !value->value ||
        sscanf(value->value, "bytes %llu-%llu/%llu %c", &start, &end, &total, &trailing) != 3) return 0;
    report.first = start;
    report.last = end;
    if (response->body.length > length) return 0;
    // Rust validates the response interval and resource identity before serving the block.
    auto* tag = HMS_Rcp_GetHeaderValue(response->headers, "etag");
    if (!tag) tag = HMS_Rcp_GetHeaderValue(response->headers, "ETag");
    if (tag && tag->value && tag->value[0] == '"' && strlen(tag->value) < sizeof(report.etag)) {
        memcpy(report.etag, tag->value, strlen(tag->value));
    }
    memcpy(output, response->body.buffer, response->body.length);
    return total;
}

extern "C" uint64_t lili_range(const char* url, const char* agent, const char* referer,
                               uint64_t first, uint8_t* output, size_t length, RangeReport* report) {
    return report ? Fetch(url, agent, referer, first, output, length, 2, *report) : 0;
}
