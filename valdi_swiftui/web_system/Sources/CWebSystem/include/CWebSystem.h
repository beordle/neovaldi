#pragma once

#include <stdint.h>
#include <time.h>

/// Has the page call the module's export `web_tasks_run` after some milliseconds. One call is outstanding at a time:
/// this takes the place of the one before.
__attribute__((import_module("web_system"), import_name("wake")))
void web_system_wake(double milliseconds);

// The names of the clocks are macros that Swift does not see.
static inline uint64_t web_system_now(clockid_t clock) {
    struct timespec time;
    clock_gettime(clock, &time);
    return (uint64_t)time.tv_sec * 1000000000 + (uint64_t)time.tv_nsec;
}
static inline uint64_t web_system_uptime(void) { return web_system_now(CLOCK_MONOTONIC); }
static inline uint64_t web_system_wall_time(void) { return web_system_now(CLOCK_REALTIME); }

/// What Foundation gives with a timer that it makes, as it lays it out.
typedef struct { long version; void* info; const void *retain, *release, *describe; } web_system_timer_context;
/// The mode that Foundation puts a timer into. There is only one on a page.
extern const void* const kCFRunLoopDefaultMode;

// Transfers over the network. The page tells the module's export `web_transfer_event` what becomes of each, by its number.

#define WEB_SYSTEM_IMPORT(name) __attribute__((import_module("web_system"), import_name(name)))

static const int32_t WEB_TRANSFER_HEAD = 0; // An answer begins: its status, and its address and fields a line each. Or a socket stands: its protocol.
static const int32_t WEB_TRANSFER_DATA = 1;
static const int32_t WEB_TRANSFER_TEXT = 2;
static const int32_t WEB_TRANSFER_END = 3; // It is complete. Or a socket closed: its code and reason.
static const int32_t WEB_TRANSFER_FAILED = 4; // With a description. The code is 1 for a redirect that was not to be followed.

WEB_SYSTEM_IMPORT("fetch")
void web_system_fetch(int32_t number, const char* url, int32_t url_size, const char* method, const char* fields, int32_t fields_size,
                      const void* body, int32_t body_size, int32_t follows_redirects);
WEB_SYSTEM_IMPORT("open_socket")
void web_system_open_socket(int32_t number, const char* url, int32_t url_size, const char* protocols, int32_t protocols_size);
WEB_SYSTEM_IMPORT("send")
void web_system_send(int32_t number, const void* bytes, int32_t size, int32_t is_text);
/// Ends a transfer that is under way, or closes a socket.
WEB_SYSTEM_IMPORT("close")
void web_system_close(int32_t number, int32_t code, const void* reason, int32_t reason_size);
