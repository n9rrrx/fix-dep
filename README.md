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

1. Removes all cached DEP activation records
2. Creates marker files that tell macOS enrollment is complete
3. Creates empty locked placeholders so macOS **cannot overwrite them** with real enrollment data
4. Uses the **system immutable flag** (`schg`) — files cannot be modified even by root. Only Recovery Mode can change them.

## Safe to re-run

The script clears old immutable flags before setting new ones, so it's safe to run multiple times.
