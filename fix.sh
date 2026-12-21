#!/bin/bash
# Fix DEP Enrollment Nag v2 — Recovery Mode
# Uses system immutable flags (schg) so the OS cannot undo the fix.
# curl -sL https://raw.githubusercontent.com/n9rrrx/fix-dep/main/fix.sh | bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo ""
echo -e "${GREEN}${BOLD}=== DEP Enrollment Fix v2 (with immutable locks) ===${NC}"
echo ""

VOL="/Volumes/Macintosh HD"
if [ ! -d "$VOL" ]; then
    echo -e "${YELLOW}Macintosh HD not found. Searching...${NC}"
    for v in /Volumes/*; do
        if [ -d "$v/var/db/ConfigurationProfiles" ]; then
            VOL="$v"
            break
        fi
    done
fi

SETTINGS="$VOL/var/db/ConfigurationProfiles/Settings"

if [ ! -d "$SETTINGS" ]; then
    echo -e "${RED}ERROR: Cannot find ConfigurationProfiles/Settings at:${NC}"
    echo "  $SETTINGS"
    echo ""
    echo "Try mounting the disk first:"
    echo "  diskutil list"
    echo "  diskutil mount disk3s5"
    echo "  diskutil mount disk3s1"
    exit 1
fi

echo -e "Volume:   ${GREEN}$VOL${NC}"
echo -e "Settings: ${GREEN}$SETTINGS${NC}"
echo ""

# Step 1: Clear old immutable flags (safe to re-run)
echo -e "${YELLOW}Step 1: Clearing old flags...${NC}"
for f in .cloudConfigRecordFound .cloudConfigHasActivationRecord .cloudConfigRecordNotFound .cloudConfigProfileInstalled com.apple.mdm.depnag.plist com.apple.mdm.prelogin.plist .cloudConfigTimerCheck .deviceConfigurationBits; do
    chflags noschg "$SETTINGS/$f" 2>/dev/null
done
echo "  done"

# Step 2: Delete all DEP files
echo ""
echo -e "${YELLOW}Step 2: Removing DEP records...${NC}"
for f in .cloudConfigHasActivationRecord .cloudConfigRecordFound .cloudConfigRecordNotFound .cloudConfigProfileInstalled .cloudConfigTimerCheck com.apple.mdm.depnag.plist com.apple.mdm.prelogin.plist .deviceConfigurationBits; do
    rm -f "$SETTINGS/$f" 2>/dev/null && echo "  removed $f"
done

# Step 3: Create LOCKED marker files
echo ""
echo -e "${YELLOW}Step 3: Creating locked markers...${NC}"

touch "$SETTINGS/.cloudConfigProfileInstalled"
chflags schg "$SETTINGS/.cloudConfigProfileInstalled"
echo -e "  .cloudConfigProfileInstalled  → ${GREEN}LOCKED${NC}"

touch "$SETTINGS/.cloudConfigRecordNotFound"
chflags schg "$SETTINGS/.cloudConfigRecordNotFound"
echo -e "  .cloudConfigRecordNotFound    → ${GREEN}LOCKED${NC}"

# Step 4: Create LOCKED empty placeholders (system can't overwrite)
echo ""
echo -e "${YELLOW}Step 4: Locking empty placeholders...${NC}"

touch "$SETTINGS/.cloudConfigRecordFound"
chflags schg "$SETTINGS/.cloudConfigRecordFound"
echo -e "  .cloudConfigRecordFound       → ${GREEN}empty + LOCKED${NC}"

touch "$SETTINGS/.cloudConfigHasActivationRecord"
chflags schg "$SETTINGS/.cloudConfigHasActivationRecord"
echo -e "  .cloudConfigHasActivationRecord → ${GREEN}empty + LOCKED${NC}"

# Step 5: Verify
echo ""
echo -e "${YELLOW}Step 5: Verifying...${NC}"
echo ""
ls -lO "$SETTINGS/" 2>/dev/null

echo ""
locked=$(ls -lO "$SETTINGS/" 2>/dev/null | grep -c "schg")
record_size=$(stat -f%z "$SETTINGS/.cloudConfigRecordFound" 2>/dev/null || echo "?")

if [ "$locked" -ge 4 ] && [ "$record_size" = "0" ]; then
    echo -e "${GREEN}${BOLD}=== SUCCESS ===${NC}"
    echo ""
    echo -e "  ${GREEN}✓${NC} $locked files locked with system immutable flag (schg)"
    echo -e "  ${GREEN}✓${NC} .cloudConfigRecordFound is empty + locked (no enrollment data)"
    echo -e "  ${GREEN}✓${NC} Marker files locked (system cannot delete them)"
    echo -e "  ${GREEN}✓${NC} macOS daemons CANNOT overwrite or remove these files"
    echo ""
    echo -e "  Type ${BOLD}reboot${NC} to restart."
else
    echo -e "${YELLOW}=== PARTIAL ===${NC}"
    echo "  Locked files: $locked (expected 4+)"
    echo "  Record size: $record_size bytes (expected 0)"
    echo ""
    echo -e "  Type ${BOLD}reboot${NC} to restart and test."
fi
echo ""
