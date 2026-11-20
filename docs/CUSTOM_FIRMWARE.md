# TRMNL X custom firmware maintenance

## v1.8.19 integration

This branch merges upstream `v1.8.19` (`450f9ca2c690ef8bf7d9f5a219b71fd49301325d`)
into our tested v1.8.18 fork (`75e2d59470361597b7fda9cdaeca169bbb4fd21e`).
The PNG decoder is now in `png_render.cpp`, the refresh policy stays in
`display.cpp`, and the timer-wake serial guard moves to `wake_init.cpp`.

FastEPD remains pinned to `4732e2271b68b51f8dc3c89b43e685b3f0b3c5a3`.
No driver code, waveform, panel timing or padding changes are included.
See [the separate driver backlog](FASTEPD_BACKLOG.md) for the reviewed gap.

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
