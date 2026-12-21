# Fix DEP Enrollment Nag

Removes the cached DEP (Device Enrollment Program) activation record from a Mac bought second-hand that still has a stale organizational assignment in Apple Business Manager.

**This does NOT bypass active device management.** It clears cached enrollment records on a device that is not enrolled and not managed.

## Usage

Boot into **Recovery Mode** (shut down → hold power button → Options → Continue), then **Utilities → Terminal**:

```sh
curl -sL https://raw.githubusercontent.com/n9rrrx/fix-dep/main/fix.sh | bash
```

Then type `reboot`.

## What it does

1. Mounts volumes (Recovery doesn't auto-mount them)
2. Removes all cached DEP activation records
3. Creates marker files that tell macOS enrollment is complete
4. Creates empty locked placeholders so macOS **cannot overwrite them** with real enrollment data
5. Locks timer files so DEP check-ins can't be scheduled
6. Uses the **system immutable flag** (`schg`) — files cannot be modified even by root or SIP-entitled daemons. Only Recovery Mode can change them.

## File categories

| File | Action | Purpose |
|------|--------|---------|
| `.cloudConfigRecordFound` | Empty + locked | No enrollment URL for system to use |
| `.cloudConfigHasActivationRecord` | Empty + locked | No DEP assignment flag |
| `.cloudConfigTimerCheck` | Empty + locked | No check-in timer |
| `.profilesDEPTimerCheck` | Empty + locked | No profile timer |
| `.cloudConfigProfileInstalled` | Marker + locked | "Already enrolled" signal |
| `.cloudConfigRecordNotFound` | Marker + locked | "No record found" signal |
| `com.apple.mdm.depnag.plist` | Deleted | Recreates as `Disabled=true` from markers |
| `com.apple.mdm.prelogin.plist` | Deleted | Clears prelogin nag |
| `.deviceConfigurationBits` | Deleted | Benign system state |

## Safe to re-run

Clears old immutable flags before setting new ones.

## v3 changelog

- v1: Delete + create markers (system recreated files on boot)
- v2: Added `schg` locks (system couldn't overwrite, but volume mounting was missing)
- v3: Added volume mounting, dual-path search, timer file locks, `.AppleSetupDone` check, per-lock error reporting. 6 locked files total.
