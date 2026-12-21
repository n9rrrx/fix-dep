#!/bin/bash
# Fix DEP Enrollment Nag v3 — Recovery Mode
# Merges volume mounting from heshhm/fix-dep with schg immutable locks.
# Safe to re-run. Only for devices that are NOT actively enrolled/managed.
#
# curl -sL https://raw.githubusercontent.com/n9rrrx/fix-dep/main/fix.sh | bash

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo ""
echo -e "${GREEN}${BOLD}=== DEP Enrollment Fix v3 ===${NC}"
echo -e "${GREEN}${BOLD}=== (volume mount + immutable locks) ===${NC}"
echo ""

# ── Step 0: Mount volumes (they may not be mounted in Recovery) ──────────
echo -e "${YELLOW}Step 0: Mounting volumes...${NC}"
for name in "Macintosh HD" "Macintosh HD - Data" "Data"; do
    diskutil mount "$name" 2>/dev/null && echo "  mounted: $name" || true
done
echo "  done"
echo ""

# ── Find the Settings directory ──────────────────────────────────────────
SETTINGS=""
# Search common volume names and both var/db and private/var/db paths
for vol in "/Volumes/Macintosh HD" "/Volumes/Data" "/Volumes/Macintosh HD - Data" /Volumes/*; do
    [ -d "$vol" ] || continue
    for sub in "var/db/ConfigurationProfiles/Settings" "private/var/db/ConfigurationProfiles/Settings"; do
        candidate="$vol/$sub"
        if [ -d "$candidate" ]; then
            SETTINGS="$candidate"
            break 2
        fi
    done
done

if [ -z "$SETTINGS" ]; then
    echo -e "${RED}ERROR: Cannot find ConfigurationProfiles/Settings on any volume.${NC}"
    echo ""
    echo "  Run these commands manually, then re-run this script:"
    echo "    diskutil list"
    echo "    diskutil mount <your system volume identifier>"
    exit 1
fi

echo -e "Settings: ${GREEN}$SETTINGS${NC}"
echo ""

# ── All target files ─────────────────────────────────────────────────────
# Category A — must exist as EMPTY + LOCKED (prevents system writing real data)
LOCK_EMPTY=(
    .cloudConfigRecordFound
    .cloudConfigHasActivationRecord
    .cloudConfigTimerCheck
    .profilesDEPTimerCheck
)

# Category B — must exist as MARKER + LOCKED (tells system "already handled")
LOCK_MARKER=(
    .cloudConfigProfileInstalled
    .cloudConfigRecordNotFound
)

# Category C — delete only; let the system recreate harmlessly
# (depnag.plist will be recreated as Disabled=true thanks to the markers,
#  deviceConfigBits is benign system state — locking either empty risks crashes)
DELETE_ONLY=(
    com.apple.mdm.depnag.plist
    com.apple.mdm.prelogin.plist
    .deviceConfigurationBits
)

ALL_FILES=("${LOCK_EMPTY[@]}" "${LOCK_MARKER[@]}" "${DELETE_ONLY[@]}")

# ── Step 1: Clear old immutable flags (makes re-runs safe) ───────────────
echo -e "${YELLOW}Step 1: Clearing old schg flags...${NC}"
for f in "${ALL_FILES[@]}"; do
    chflags noschg "$SETTINGS/$f" 2>/dev/null || true
done
echo "  done"

# ── Step 2: Delete everything ────────────────────────────────────────────
echo ""
echo -e "${YELLOW}Step 2: Removing all DEP records...${NC}"
for f in "${ALL_FILES[@]}"; do
    if rm -f "$SETTINGS/$f" 2>/dev/null; then
        echo "  removed $f"
    fi
done

# ── Step 3: Create locked empty placeholders (Category A) ────────────────
echo ""
echo -e "${YELLOW}Step 3: Creating locked empty placeholders...${NC}"
fail=0
for f in "${LOCK_EMPTY[@]}"; do
    touch "$SETTINGS/$f"
    if chflags schg "$SETTINGS/$f"; then
        echo -e "  $f → ${GREEN}empty + LOCKED${NC}"
    else
        echo -e "  $f → ${RED}LOCK FAILED${NC}"
        fail=1
    fi
done

# ── Step 4: Create locked marker files (Category B) ─────────────────────
echo ""
echo -e "${YELLOW}Step 4: Creating locked marker files...${NC}"
for f in "${LOCK_MARKER[@]}"; do
    touch "$SETTINGS/$f"
    if chflags schg "$SETTINGS/$f"; then
        echo -e "  $f → ${GREEN}LOCKED${NC}"
    else
        echo -e "  $f → ${RED}LOCK FAILED${NC}"
        fail=1
    fi
done

# ── Step 5: Ensure .AppleSetupDone exists (skips Setup Assistant) ────────
echo ""
echo -e "${YELLOW}Step 5: Checking .AppleSetupDone...${NC}"
# Find the Data volume for /var/db/.AppleSetupDone
for vol in "/Volumes/Data" "/Volumes/Macintosh HD - Data" "/Volumes/Macintosh HD"; do
    for sub in "private/var/db" "var/db"; do
        asd="$vol/$sub/.AppleSetupDone"
        if [ -d "$(dirname "$asd")" ]; then
            if [ -f "$asd" ]; then
                echo "  .AppleSetupDone already exists at $asd"
            else
                touch "$asd" && echo "  created $asd" || true
            fi
            break 2
        fi
    done
done

# ── Step 6: Verify ──────────────────────────────────────────────────────
echo ""
echo -e "${YELLOW}Step 6: Verifying...${NC}"
echo ""
ls -lO "$SETTINGS/" 2>/dev/null
echo ""

locked=$(ls -lO "$SETTINGS/" 2>/dev/null | grep -c "schg" || echo 0)
record_size=$(stat -f%z "$SETTINGS/.cloudConfigRecordFound" 2>/dev/null || echo "?")
has_profile_installed=$([ -f "$SETTINGS/.cloudConfigProfileInstalled" ] && echo "yes" || echo "no")
has_record_not_found=$([ -f "$SETTINGS/.cloudConfigRecordNotFound" ] && echo "yes" || echo "no")

expected_locked=$(( ${#LOCK_EMPTY[@]} + ${#LOCK_MARKER[@]} ))

if [ "$locked" -ge "$expected_locked" ] && [ "$record_size" = "0" ] && [ "$has_profile_installed" = "yes" ] && [ "$has_record_not_found" = "yes" ] && [ "$fail" -eq 0 ]; then
    echo -e "${GREEN}${BOLD}=== SUCCESS ===${NC}"
    echo ""
    echo -e "  ${GREEN}✓${NC} $locked files locked with system immutable flag (schg)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigRecordFound → empty + locked (no enrollment URL)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigProfileInstalled → locked (system thinks enrolled)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigRecordNotFound → locked (system thinks no record)"
    echo -e "  ${GREEN}✓${NC} Timer files locked empty (no check-in schedule)"
    echo -e "  ${GREEN}✓${NC} depnag/prelogin deleted (will recreate as Disabled=true)"
    echo ""
    echo -e "  macOS daemons ${BOLD}CANNOT${NC} overwrite or remove locked files."
    echo -e "  Only running this script again from Recovery can change them."
    echo ""
    echo -e "  Type ${BOLD}reboot${NC} to restart your Mac."
else
    echo -e "${YELLOW}${BOLD}=== PARTIAL ===${NC}"
    echo ""
    echo "  Locked files: $locked (expected $expected_locked)"
    echo "  Record size: $record_size bytes (expected 0)"
    echo "  ProfileInstalled marker: $has_profile_installed"
    echo "  RecordNotFound marker: $has_record_not_found"
    [ "$fail" -ne 0 ] && echo -e "  ${RED}Some chflags schg calls failed — are you in Recovery Mode?${NC}"
    echo ""
    echo -e "  Type ${BOLD}reboot${NC} to restart and test."
fi
echo ""
