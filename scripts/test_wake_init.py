#!/usr/bin/env python3
"""Exercise the X boot path with a disconnected console and a fake ESP timer."""

import os
from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def main():
    wake = (ROOT / "src/wake_init.cpp").read_text()
    sleep = (ROOT / "src/sleep_session.cpp").read_text()
    limit = next(line for line in sleep.splitlines() if line.startswith("#define AWAKE_TIME_LIMIT_MS "))
    timer = sleep[sleep.index("static void awake_time_limit_reached"):sleep.index("\n}", sleep.index("void awake_time_limit_start")) + 2]
    boot = wake[wake.index("void wait_for_serial()"):wake.index("void initPeripherals(")]
    source = r"""
#include <cassert>
#include <cstdint>
#include <cstring>
#define BOARD_TRMNL_X
#define Log_info(...)
#define Log_error(...)
enum { ESP_OK, ESP_SLEEP_WAKEUP_UNDEFINED, ESP_SLEEP_WAKEUP_TIMER, ESP_SLEEP_WAKEUP_EXT0 };
static int cause;
static unsigned long elapsed;
static bool Serial = false;
static int esp_sleep_get_wakeup_cause() { return cause; }
static unsigned long millis() { return elapsed; }
static void delay(int ms) { elapsed += ms; }
static int esp_cpu_get_cycle_count() { return 240; }
static int esp_rom_get_cpu_ticks_per_us() { return 240; }
static bool read_verbose_logging() { return true; }
static void set_verbose_logging(bool) {}

struct esp_timer_create_args_t { void (*callback)(void *); const char *name; };
using esp_timer_handle_t = int;
static esp_timer_create_args_t saved;
static uint64_t deadline_us;
static const char *panic;
static int esp_timer_create(const esp_timer_create_args_t *args, esp_timer_handle_t *handle) {
    saved = *args;
    *handle = 1;
    return ESP_OK;
}
static void esp_timer_start_once(esp_timer_handle_t handle, uint64_t us) {
    assert(handle == 1 && deadline_us == 0 && elapsed == 0);
    deadline_us = us;
}
static void esp_system_abort(const char *message) { panic = message; }
""" + limit + "\n" + timer + "\n" + boot + r"""
static void check(int reason, unsigned long expected_wait) {
    cause = reason;
    elapsed = deadline_us = 0;
    panic = nullptr;
    bootEarly();
    assert(elapsed == expected_wait);
    assert(deadline_us == 1200ULL * 1000000 && saved.callback);
    saved.callback(nullptr);
    assert(panic && std::strcmp(panic, "Awake time limit reached") == 0);
}
int main() {
#ifdef WAIT_FOR_SERIAL
    check(ESP_SLEEP_WAKEUP_UNDEFINED, 2000);
#else
    check(ESP_SLEEP_WAKEUP_UNDEFINED, 0);
#endif
    check(ESP_SLEEP_WAKEUP_TIMER, 0);
    check(ESP_SLEEP_WAKEUP_EXT0, 0);
}
"""
    with tempfile.TemporaryDirectory(prefix="trmnl-boot-") as directory:
        binary = Path(directory) / "test"
        for flags in ([], ["-DWAIT_FOR_SERIAL=1"]):
            subprocess.run([os.getenv("CXX", "c++"), "-std=c++17", *flags, "-x", "c++", "-", "-o", binary],
                           input=source, text=True, check=True)
            subprocess.run([binary], check=True)
    print("X boot: watchdog and serial waits on reset, timer and touch wakes PASS (release and dev)")


if __name__ == "__main__":
    main()
