# Fix DEP Enrollment Nag

Removes the cached DEP (Device Enrollment Program) activation record from a Mac that was purchased second-hand and still has a stale organizational assignment in Apple Business Manager.

**This does NOT bypass active device management.** It clears cached enrollment records on a device that is not enrolled and not managed, to suppress the enrollment prompt until the serial number is properly released by the previous organization.

## Usage

Boot into **Recovery Mode** (shut down → hold power button → Options → Continue), open **Utilities → Terminal**, and run:

```sh
curl -sL https://raw.githubusercontent.com/n9rrrx/fix-dep/main/fix.sh | bash
```

Then type `reboot`.

## What it does

1. Removes cached DEP activation records from `/var/db/ConfigurationProfiles/Settings/`
2. Creates marker files (`.cloudConfigProfileInstalled`, `.cloudConfigRecordNotFound`) that tell macOS the enrollment check is complete

## Requirements

- Must be run from **Recovery Mode** (SIP prevents these changes from the live OS)
- The device must **not** be actively enrolled or managed
