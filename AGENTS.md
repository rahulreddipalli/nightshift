# Nightshift
- Preserve existing Apollo/Artemis streaming and pairing; do not rewrite decoders.
- Keep host API read-only and certificate pinned. Never commit local credentials.
- No performance, pump or fan changes. Hardware control is opt-in and must fail safe.
- Never claim true headless wake or automatic mode restoration without tests on actual hardware.
- Run host unittest and Flutter tests when available. Explain untested targets.
