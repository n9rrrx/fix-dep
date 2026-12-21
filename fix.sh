#!/bin/bash
# Fix DEP Enrollment Nag v5 — Recovery Mode
# Correctly targets the DATA volume (not Recovery/Base System).
# Uses system immutable flags (schg) so the OS cannot undo the fix.
#
# curl -sL https://raw.githubusercontent.com/n9rrrx/fix-dep/main/fix.sh | bash

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo ""
echo -e "${GREEN}${BOLD}=== DEP Enrollment Fix v5 ===${NC}"
echo -e "${GREEN}${BOLD}=== (unlock + correct volume + immutable locks) ===${NC}"
echo ""

# ── Step 0: Unlock and mount the Data volume ──────────────────────────
echo -e "${YELLOW}Step 0: Unlocking and mounting volumes...${NC}"
echo ""

# The Data volume is likely FileVault-encrypted. Try to unlock it first.
# diskutil apfs unlockVolume will prompt for the passphrase interactively.
DATA_UNLOCKED=0
for disk in disk3s5 disk2s5 disk3s1; do
    # Check if this disk exists and is locked
    if diskutil info "$disk" 2>/dev/null | grep -q "FileVault"; then
        echo -e "  ${YELLOW}Volume $disk is FileVault-encrypted. Unlocking...${NC}"
        echo -e "  ${BOLD}Enter your Mac login password when prompted:${NC}"
        echo ""
        if diskutil apfs unlockVolume "$disk"; then
            echo ""
            echo -e "  ${GREEN}✓ Unlocked $disk${NC}"
            DATA_UNLOCKED=1
            break
        else
            echo -e "  ${RED}Failed to unlock $disk — trying next...${NC}"
        fi
    fi
done

# If nothing needed unlocking, try regular mounts
if [ "$DATA_UNLOCKED" -eq 0 ]; then
    echo "  No FileVault volumes found to unlock (or already unlocked)"
fi

# Now mount the volumes
for name in "Data" "Macintosh HD - Data" "Macintosh HD"; do
    diskutil mount "$name" 2>/dev/null && echo "  mounted: $name" || true
done
# Also try by disk identifier
for disk in disk3s5 disk3s1 disk2s5 disk2s1; do
    diskutil mount "$disk" 2>/dev/null && echo "  mounted: $disk" || true
done
echo ""
echo "  done"
echo ""

# ── Find the Settings directory on the DATA volume ─────────────────────
# CRITICAL: Skip Recovery, Base System, Preboot, VM, Update volumes.
# The Data volume has the real ConfigurationProfiles we need to modify.
SETTINGS=""
SKIP_PATTERN="Base System|Recovery|Preboot|VM$|Update$|xarts|iSCPreboot|Hardware"

# Check known Data volume paths FIRST
for vol in "/Volumes/Data" "/Volumes/Macintosh HD - Data"; do
    [ -d "$vol" ] || continue
    for sub in "private/var/db/ConfigurationProfiles/Settings" "var/db/ConfigurationProfiles/Settings"; do
        candidate="$vol/$sub"
        if [ -d "$candidate" ]; then
            SETTINGS="$candidate"
            echo -e "  Found on Data volume: ${GREEN}$candidate${NC}"
            break 2
        fi
    done
done

# If not found, search other volumes but SKIP system/recovery ones
if [ -z "$SETTINGS" ]; then
    for vol in /Volumes/*; do
        [ -d "$vol" ] || continue
        # Skip Recovery, Base System, and other non-data volumes
        volname=$(basename "$vol")
        if echo "$volname" | grep -qE "$SKIP_PATTERN"; then
            echo -e "  Skipping: $volname (not a data volume)"
            continue
        fi
        for sub in "private/var/db/ConfigurationProfiles/Settings" "var/db/ConfigurationProfiles/Settings"; do
            candidate="$vol/$sub"
            if [ -d "$candidate" ]; then
                SETTINGS="$candidate"
                echo -e "  Found on: ${GREEN}$candidate${NC}"
                break 2
            fi
        done
    done
fi

if [ -z "$SETTINGS" ]; then
    echo -e "${RED}ERROR: Cannot find ConfigurationProfiles/Settings on any data volume.${NC}"
    echo ""
    echo "  Available volumes:"
    ls -d /Volumes/*/ 2>/dev/null | sed 's/^/    /'
    echo ""
    echo "  Try mounting your data volume manually:"
    echo "    diskutil list"
    echo "    diskutil mount diskXsY   (the Data or Macintosh HD - Data volume)"
    echo "  Then re-run this script."
    exit 1
fi

echo ""
echo -e "Settings: ${GREEN}${BOLD}$SETTINGS${NC}"

# Safety check: warn if this looks like a Recovery/Base System volume
if echo "$SETTINGS" | grep -qiE "Base System|Recovery"; then
    echo -e "${RED}${BOLD}WARNING: This path looks like the Recovery volume, NOT your data volume!${NC}"
    echo -e "${RED}The fix would be applied to the wrong disk. Aborting.${NC}"
    echo ""
    echo "  Mount your Data volume and try again:"
    echo "    diskutil list"
    echo "    diskutil mount diskXsY"
    exit 1
fi
echo ""

# ── File categories ────────────────────────────────────────────────────
# Category A — EMPTY + LOCKED (prevents system writing real data)
LOCK_EMPTY=(
    .cloudConfigRecordFound
    .cloudConfigHasActivationRecord
    .cloudConfigTimerCheck
    .profilesDEPTimerCheck
)

# Category B — MARKER + LOCKED (tells system "already handled")
LOCK_MARKER=(
    .cloudConfigProfileInstalled
    .cloudConfigRecordNotFound
)

# Category C — DELETE ONLY (system recreates harmlessly)
DELETE_ONLY=(
    com.apple.mdm.depnag.plist
    com.apple.mdm.prelogin.plist
    .deviceConfigurationBits
)

ALL_FILES=("${LOCK_EMPTY[@]}" "${LOCK_MARKER[@]}" "${DELETE_ONLY[@]}")

# ── Step 1: Clear old immutable flags ──────────────────────────────────
echo -e "${YELLOW}Step 1: Clearing old schg flags...${NC}"
for f in "${ALL_FILES[@]}"; do
    chflags noschg "$SETTINGS/$f" 2>/dev/null || true
done
echo "  done"

# ── Step 2: Delete everything ──────────────────────────────────────────
echo ""
echo -e "${YELLOW}Step 2: Removing all DEP records...${NC}"
for f in "${ALL_FILES[@]}"; do
    if rm -f "$SETTINGS/$f" 2>/dev/null; then
        echo "  removed $f"
    fi
done

# ── Step 3: Create locked empty placeholders ───────────────────────────
echo ""
echo -e "${YELLOW}Step 3: Creating locked empty placeholders...${NC}"
fail=0
for f in "${LOCK_EMPTY[@]}"; do
    touch "$SETTINGS/$f"
    if chflags schg "$SETTINGS/$f"; then
        echo -e "  $f → ${GREEN}empty + LOCKED${NC}"
    else
        echo -e "  $f → ${RED}LOCK FAILED (are you in Recovery?)${NC}"
        fail=1
    fi
done

# ── Step 4: Create locked marker files ─────────────────────────────────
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

# ── Step 5: Ensure .AppleSetupDone exists ──────────────────────────────
echo ""
echo -e "${YELLOW}Step 5: Checking .AppleSetupDone...${NC}"
for vol in "/Volumes/Data" "/Volumes/Macintosh HD - Data" "/Volumes/Macintosh HD"; do
    for sub in "private/var/db" "var/db"; do
        asd="$vol/$sub/.AppleSetupDone"
        if [ -d "$(dirname "$asd")" ]; then
            if [ -f "$asd" ]; then
                echo "  already exists at $asd"
            else
                touch "$asd" && echo "  created $asd" || true
            fi
            break 2
        fi
    done
done

# ── Step 6: Verify ────────────────────────────────────────────────────
echo ""
echo -e "${YELLOW}Step 6: Verifying...${NC}"
echo ""
ls -lO "$SETTINGS/" 2>/dev/null

echo ""
locked=$(ls -lO "$SETTINGS/" 2>/dev/null | grep -c "schg" || echo 0)
record_size=$(stat -f%z "$SETTINGS/.cloudConfigRecordFound" 2>/dev/null || echo "?")
has_pi=$([ -f "$SETTINGS/.cloudConfigProfileInstalled" ] && echo "yes" || echo "no")
has_rnf=$([ -f "$SETTINGS/.cloudConfigRecordNotFound" ] && echo "yes" || echo "no")
expected=$(( ${#LOCK_EMPTY[@]} + ${#LOCK_MARKER[@]} ))

if [ "$locked" -ge "$expected" ] && [ "$record_size" = "0" ] && [ "$has_pi" = "yes" ] && [ "$has_rnf" = "yes" ] && [ "$fail" -eq 0 ]; then
    echo -e "${GREEN}${BOLD}=== SUCCESS ===${NC}"
    echo ""
    echo -e "  ${GREEN}✓${NC} $locked files locked with system immutable flag (schg)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigRecordFound → empty + locked (no enrollment URL)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigProfileInstalled → locked (system thinks enrolled)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigRecordNotFound → locked (system thinks no record)"
    echo -e "  ${GREEN}✓${NC} Timer files locked empty (no check-in schedule)"
    echo -e "  ${GREEN}✓${NC} depnag/prelogin deleted (will recreate as Disabled=true)"
    echo ""
    echo -e "  ${BOLD}Volume: $(echo "$SETTINGS" | sed 's|/private/var.*||;s|/var.*||')${NC}"
    echo -e "  macOS daemons ${BOLD}CANNOT${NC} overwrite or remove locked files."
    echo ""
    echo -e "  Type ${BOLD}reboot${NC} to restart your Mac."
else
    echo -e "${YELLOW}${BOLD}=== PARTIAL ===${NC}"
    echo ""
    echo "  Locked files: $locked (expected $expected)"
    echo "  Record size: $record_size bytes (expected 0)"
    echo "  ProfileInstalled: $has_pi"
    echo "  RecordNotFound: $has_rnf"
    [ "$fail" -ne 0 ] && echo -e "  ${RED}Some locks failed — are you in Recovery Mode?${NC}"
    echo ""
    echo -e "  Type ${BOLD}reboot${NC} to restart and test."
fi
echo ""
