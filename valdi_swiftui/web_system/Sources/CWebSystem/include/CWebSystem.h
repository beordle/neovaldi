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
