# Hardware validation and next milestones

Target: RTX 5090 water-cooled host, X870I AORUS PRO ICE, nine Corsair ML120 RGB Elite fans, motherboard ARGB waterblocks, 1440p 480 Hz OLED and a 5600X/5060 Velka 3 client. No power or cooling changes.

## First: prove S3 headless behavior

1. Run `powercfg /a` and confirm S3, then test Wake-on-LAN from S3.
2. Configure Apollo to create its per-client virtual display. In a test stream, use Windows Display Settings to disconnect physical displays from the desktop.
3. Ensure a fallback local display can be restored (local shortcut or remote recovery). Apollo removes virtual displays once the app quits, so disconnection and reactivation behavior must be tested *both after closing the app and during a paused stream*. A persistent dummy display may be necessary, but a dummy does not guarantee POST output priority.
4. Observe resume repeatedly with the physical monitors in standby; record whether any panel lights, input notification, or other illumination appears. S3 normally avoids full POST, but firmware and display link initialization vary.
5. Test keyboard wake and local restoration before enabling auto-sleep. Do not assume software can guarantee dark cold boots. OLED should remain powered to allow pixel maintenance.

## Second: test lighting

- Set Corsair Device Memory Mode to black where available. Do not disable iCUE cooling control or change fan curves.
- Verify all 9 fan LED devices are discoverable using the official Corsair SDK. A persistent SDK process is needed to retain exclusive control; release it to restore local effects. No controller-specific assumptions are made in v0.1.
- Check actual motherboard ARGB support in OpenRGB; avoid overlapping control with iCUE or RGB Fusion. Default hardware lighting should be black. Ensure GPU and CPU blocks obey the desired state.
- Test sleep, resume and unexpected reboots. RGB from hardware defaults before Windows loads requires firmware/controller configuration.

## Third: integration

`remote_commands`, `local_commands`, and `before_sleep_commands` are configurable host-only arrays of argv arrays, e.g.:

```json
{
  "remote_commands": [["C:\\Tools\\quiet-mode.exe", "remote"]],
  "local_commands": [["C:\\Tools\\quiet-mode.exe", "local"]],
  "before_sleep_commands": []
}
```

This example requires your own actual executable; none of these fictional adapters are bundled. Commands have no shell and a 30-second timeout. Use locally trusted utilities only. Avoid using the same hook to control RGB and pumps.

Apollo hooks occur *after* the host wakes. To ensure monitors never illuminate during resume, prepare hardware and display topology before S3. A proper staged hardware integration needs Windows Raw Input from a known physical keyboard/mouse, an explicit local restore hotkey and native display configuration APIs, not merely GetLastInputInfo. GetLastInputInfo is used only as a conservative post-stream sleep guard here.

## Remaining development

- Hardware-specific mode controller (Windows user session), keyboard device filtering, safe restoration on wake, iCUE SDK persistent connection and motherboard ARGB backend.
- Correctly observing Apollo connection/disconnection and app exit; full integration tests with paired devices.
- Per-game stream profile overrides if supported by exact client versions.
- Playnite integration for apps not yet published to Apollo.
- Controller-first UX testing; no claim of full gamepad navigation yet.
- Video surface embedding or a small Artemis/Qt fork only if external handoff is not seamless enough. Do not rewrite hardware decoding.
- Optional per-device token rotation and VPN wake relay; no public exposure.
- Signed release builds after real Flutter CI passes.
