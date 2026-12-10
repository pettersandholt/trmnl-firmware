# TRMNL X custom firmware maintenance

## v1.8.21 integration

Built from our v1.8.19 wake fix `d57952f` and upstream v1.8.21 `43ee9a2`.
The separate backport of [#911](https://github.com/usetrmnl/trmnl-firmware/pull/911)
counts recognized taps across deep sleep and caps the menu and tutorial at two
minutes. A wake with no recognized gesture still preserves the dashboard and timer.
Cached left/right navigation stays offline.

The three X environments retain the regional FastEPD pin `4732e22`.
`TRMNL_X_REGIONAL_FASTEPD` identifies this pin. Dynamic panel power timeouts,
the missing-clock workaround, factory/QA power tests and panel power timing
telemetry are deferred on this driver. An unchanged dashboard does not power
up the panel for a measurement. See [the driver backlog](FASTEPD_BACKLOG.md).

### Battery comparison

On normal display requests the Diagnostics header includes three cumulative
RTC counters. `touchbar_wakes` counts entries to the GPIO touch handler
(including locked wakes). `no_gesture_wakes` counts the unlocked subset with
no recognized gesture. `time_sync_failures` counts failed clock syncs. Deep
sleep retains the counters. A reset can start a new series. Retries do not
clear or increment the counters. Collection requires no additional radio wake
or flash write.

For the unplugged trial, capture the ordinary device check-ins on the private
server, retaining only build, timestamp, USB state, voltage, wake duration,
wake source and these counters. The dashboard's /device endpoint stores only
the latest battery sample and omits Diagnostics. Keep the same 60-second sleep
interval, Wi-Fi, workload, and comparable starting voltage on both builds.
Compare 48 hours on the candidate with 48 hours on v1.8.18 `75e2d59`.
Older firmware does not report the new counters. Compare raw voltage trends at
matched charge levels and elapsed time. Percentages and derived remaining mAh
use different curves. Confirm runtime with a longer trial.

## Intentional differences from upstream

| Area | Why it remains / integration rule | Verification |
| --- | --- | --- |
| `frame_diff` and native gray4 rendering | Preserve all 16 gray levels, unchanged-image skipping and up to four regions. Keep the 80% regional height/coverage limit. | Native frame-diff tests; physical grayscale/edge checks still needed. |
| Previous-frame handoff in `display_session.cpp` | Capture only an actually displayed, native gray4 image. Pass it to the renderer before purge/write, then free it. A reported rendering failure leaves the new image out of the cache and baseline. | `test_display_session.py` runs production excerpts with ASan/UBSan. |
| Refresh policy in `display.cpp` | After seven regional refreshes, the next render does a full cleanup. Invalid baselines, compatibility mode, temperature profiles and driver errors retain full-refresh fallbacks. | `test_refresh_policy.py`; native planner tests. |
| Physical-screen invalidation | Reuse upstream's message recovery. Menus, tutorial, lock prompts, QA screens, wipes and touch indicators also call `DisplayedImage::cover()`. The saved filename remains available for restoration. | Retained-state behavior plus source-order checks. |
| FastEPD regional/DMA fork | Stock lacks multi-region driving and our DMA clear-buffer synchronization. | Driver `tests/run_clear_dma.sh`, ASan/UBSan. |
| Logger hardening | v1.8.19 now frees serial-only allocations and passes formatted text through `%s`. Use the upstream logger with runtime control. | `test_app_logger.py` also checks that disabling serial leaves error storage enabled. |
| Timer-wake serial skip | Avoid waiting for a debug USB console during scheduled updates. Upstream's timer-wake no-logo behavior is already retained. | Source review; wake duration still needs device measurement. |
| Local menu mode | `TRMNL_X_LOCAL_MENU_ONLY` keeps cached back/forward navigation, hides cloud-only Special actions and avoids holding Wi-Fi awake after a tap. Offline actions keep the existing timer deadline. The upstream lock, tutorial, diagnostics, Wi-Fi reset and shutdown stay available. | `test_local_menu.py`, local/cloud modes with/without tutorial. |
| LilyGo device-table guard | Our retained driver lacks the newer LilyGo display enum. Keep its row restricted to that board. | X firmware build; this does not claim support for LilyGo with the old driver. |

No dashboard or collector changes are required. No `.env` changes required.
Do not implement cloud API actions in the dashboard merely to complete a firmware merge.

## Validation commands

With PlatformIO on PATH, from the firmware repository:

```sh
pio test -e native
python3 scripts/test_app_logger.py
python3 scripts/test_display_session.py
python3 scripts/test_local_menu.py
python3 scripts/test_refresh_policy.py
pio run -e TRMNL_X_dev
```

Run `bash tests/run_clear_dma.sh` separately from a checkout of the exact FastEPD
pin. It tests the driver's production mask/clear functions, not ESP32 peripherals.
Host harnesses use production excerpts with explicit I/O stubs; they are not
the complete upstream simulator suite or hardware tests.

## Before approving a flash

- Build again after the merge commit so the image reports its actual commit.
- Keep the previous approved application image and existing device backups.
- Verify a small text edit, distant simultaneous changes, unchanged frames,
  seven regional updates followed by full cleanup, and all gray levels.
- Verify menu/tutorial/error/indicator recovery with both changed and unchanged
  dashboard filenames; no stale menu pixels or scheduled logo interstitial.
- Verify scheduled Wi-Fi recovery and measure wake/battery behavior separately.
- Flash only with explicit approval and the verified device/active application
  slot. A successful host build does not authorize flashing.

## Scope limits and future updates

v1.8.19 includes the retry for truncated HTTP 200 downloads, the extended
inactivity timeout and slow-download fixes for the X modem. The X handles
reported PNG decode and panel transfer failures before committing cache state.
The upstream PNG preflight itself still only validates the header.

For each future stable release, compare this inventory with upstream, remove a
custom patch only after an equivalent behavior is tested, and update its tests
when code moves. Review firmware integration and driver changes separately.
Non-timing driver follow-ups and hardware/timing experiments are distinct steps;
do not silently replace the pinned driver during an otherwise routine merge.
