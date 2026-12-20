#!/bin/bash
# Fix DEP Enrollment Nag — Run this from Recovery Mode Terminal
# Usage: curl -sL https://raw.githubusercontent.com/n9rrrx/fix-dep/main/fix.sh | bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo ""
echo -e "${GREEN}=== DEP Enrollment Fix ===${NC}"
echo ""

# Find the volume
VOL="/Volumes/Macintosh HD"
if [ ! -d "$VOL" ]; then
    echo -e "${YELLOW}Macintosh HD not found at default path. Looking...${NC}"
    # Try to find it
    for v in /Volumes/*; do
        if [ -d "$v/var/db/ConfigurationProfiles" ]; then
            VOL="$v"
            break
        fi
    done
fi

SETTINGS="$VOL/var/db/ConfigurationProfiles/Settings"

if [ ! -d "$SETTINGS" ]; then
    echo -e "${RED}ERROR: Cannot find ConfigurationProfiles/Settings at $SETTINGS${NC}"
    echo "Make sure you're running this from Recovery Mode."
    exit 1
fi

echo -e "Volume: ${GREEN}$VOL${NC}"
echo -e "Settings: ${GREEN}$SETTINGS${NC}"
echo ""

# Step 1: Remove cached DEP records
echo -e "${YELLOW}Removing cached DEP records...${NC}"
rm -f "$SETTINGS/.cloudConfigHasActivationRecord" 2>/dev/null && echo "  removed .cloudConfigHasActivationRecord" || echo "  .cloudConfigHasActivationRecord not found (OK)"
rm -f "$SETTINGS/.cloudConfigRecordFound" 2>/dev/null && echo "  removed .cloudConfigRecordFound" || echo "  .cloudConfigRecordFound not found (OK)"
rm -f "$SETTINGS/.cloudConfigTimerCheck" 2>/dev/null && echo "  removed .cloudConfigTimerCheck" || echo "  .cloudConfigTimerCheck not found (OK)"
rm -f "$SETTINGS/com.apple.mdm.depnag.plist" 2>/dev/null && echo "  removed com.apple.mdm.depnag.plist" || echo "  .depnag not found (OK)"
rm -f "$SETTINGS/com.apple.mdm.prelogin.plist" 2>/dev/null && echo "  removed com.apple.mdm.prelogin.plist" || echo "  .prelogin not found (OK)"
rm -f "$SETTINGS/.deviceConfigurationBits" 2>/dev/null && echo "  removed .deviceConfigurationBits" || echo "  .deviceConfigurationBits not found (OK)"

# Step 2: Create fake marker files
echo ""
echo -e "${YELLOW}Creating marker files...${NC}"
touch "$SETTINGS/.cloudConfigProfileInstalled" && echo "  created .cloudConfigProfileInstalled"
touch "$SETTINGS/.cloudConfigRecordNotFound" && echo "  created .cloudConfigRecordNotFound"

# Step 3: Verify
echo ""
echo -e "${YELLOW}Verifying...${NC}"
echo ""
ls -la "$SETTINGS/" 2>/dev/null

echo ""

# Check results
if [ -f "$SETTINGS/.cloudConfigProfileInstalled" ] && [ -f "$SETTINGS/.cloudConfigRecordNotFound" ] && [ ! -f "$SETTINGS/.cloudConfigRecordFound" ] && [ ! -f "$SETTINGS/.cloudConfigHasActivationRecord" ]; then
    echo -e "${GREEN}=== SUCCESS ===${NC}"
    echo ""
    echo "DEP records removed and markers created."
    echo "Type 'reboot' to restart your Mac."
else
    echo -e "${RED}=== PARTIAL ===${NC}"
    echo ""
    if [ -f "$SETTINGS/.cloudConfigRecordFound" ]; then
        echo -e "${RED}WARNING: .cloudConfigRecordFound still exists!${NC}"
    fi
    if [ -f "$SETTINGS/.cloudConfigHasActivationRecord" ]; then
        echo -e "${RED}WARNING: .cloudConfigHasActivationRecord still exists!${NC}"
    fi
    echo "The marker files were created, which may still help."
    echo "Type 'reboot' to restart and test."
fi
echo ""
