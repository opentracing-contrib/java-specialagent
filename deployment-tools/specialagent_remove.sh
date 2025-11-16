#!/bin/bash
#
# SpecialAgent Removal Script with Before/After Status Checks
# For GlassFish Application Server
#

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration Variables - EDIT THESE
GLASSFISH_HOME="${HOME}/phis/glassfish4"
DOMAIN_NAME="domain1"
ASADMIN="${GLASSFISH_HOME}/bin/asadmin"
ASENV_CONF="${GLASSFISH_HOME}/glassfish/config/asenv.conf"

echo -e "${BLUE}=============================================${NC}"
echo -e "${BLUE}SpecialAgent Removal Script${NC}"
echo -e "${BLUE}=============================================${NC}"
echo ""

# Function to print status
print_status() {
    local status=$1
    local message=$2
    if [ "$status" = "OK" ]; then
        echo -e "${GREEN}[✓]${NC} $message"
    elif [ "$status" = "WARN" ]; then
        echo -e "${YELLOW}[!]${NC} $message"
    elif [ "$status" = "ERROR" ]; then
        echo -e "${RED}[✗]${NC} $message"
    else
        echo -e "${BLUE}[i]${NC} $message"
    fi
}

print_section() {
    echo ""
    echo -e "${BLUE}--- $1 ---${NC}"
}

ask_continue() {
    echo ""
    read -p "Continue? (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Removal cancelled."
        exit 0
    fi
}

#===========================================
# STEP 1: Show Current State (BEFORE)
#===========================================
print_section "STEP 1: Current SpecialAgent Configuration (BEFORE REMOVAL)"

echo ""
echo "=== Current JVM Options (SpecialAgent related) ==="
if $ASADMIN list-jvm-options 2>/dev/null | grep -E 'javaagent.*special|sa\.|jaeger' > /tmp/jvm_options_before_removal.txt; then
    cat /tmp/jvm_options_before_removal.txt
    SPECIALAGENT_EXISTS=true
    print_status "INFO" "Found SpecialAgent JVM options"
else
    echo "(none found)"
    print_status "INFO" "No SpecialAgent JVM options found"
    SPECIALAGENT_EXISTS=false
fi

echo ""
echo "=== Current Environment Variables (JAEGER) in asenv.conf ==="
if grep -E "JAEGER" "$ASENV_CONF" > /tmp/asenv_before_removal.txt 2>/dev/null; then
    cat /tmp/asenv_before_removal.txt
    JAEGER_EXISTS=true
    print_status "INFO" "Found JAEGER environment variables"
else
    echo "(none found)"
    print_status "INFO" "No JAEGER environment variables found"
    JAEGER_EXISTS=false
fi

if [ "$SPECIALAGENT_EXISTS" = false ] && [ "$JAEGER_EXISTS" = false ]; then
    print_status "INFO" "No SpecialAgent configuration found. Nothing to remove."
    exit 0
fi

ask_continue

#===========================================
# STEP 2: Backup Before Removal
#===========================================
print_section "STEP 2: Backup Current Configuration"

BACKUP_DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="/tmp/specialagent_removal_backup_${BACKUP_DATE}"
mkdir -p "$BACKUP_DIR"

cp "$ASENV_CONF" "${BACKUP_DIR}/asenv.conf.backup"
print_status "OK" "Backed up asenv.conf"

$ASADMIN list-jvm-options > "${BACKUP_DIR}/jvm_options_full.txt" 2>/dev/null || true
print_status "OK" "Backed up JVM options"

echo ""
print_status "INFO" "Backups saved to: ${BACKUP_DIR}"

#===========================================
# STEP 3: Remove JVM Options
#===========================================
print_section "STEP 3: Remove SpecialAgent JVM Options"

if [ "$SPECIALAGENT_EXISTS" = true ]; then
    echo ""
    print_status "INFO" "Removing SpecialAgent JVM options..."

    # Read each option and remove it
    while IFS= read -r option; do
        echo "Removing: $option"
        # Extract the option value (remove leading -)
        clean_option=$(echo "$option" | sed 's/^-//')

        # Try to delete it
        if $ASADMIN delete-jvm-options "-${clean_option}" 2>/dev/null; then
            print_status "OK" "Removed: $option"
        else
            print_status "WARN" "Failed to remove (may not exist): $option"
        fi
    done < /tmp/jvm_options_before_removal.txt
else
    print_status "INFO" "No JVM options to remove"
fi

#===========================================
# STEP 4: Remove Environment Variables
#===========================================
print_section "STEP 4: Remove JAEGER Environment Variables"

if [ "$JAEGER_EXISTS" = true ]; then
    echo ""
    print_status "INFO" "Removing JAEGER configuration from asenv.conf..."

    # Remove JAEGER lines
    sed -i.removal_backup '/JAEGER_SERVICE_NAME/d; /JAEGER_AGENT_HOST/d; /JAEGER_AGENT_PORT/d; /JAEGER_SAMPLER_TYPE/d; /JAEGER_SAMPLER_PARAM/d; /^export JAEGER/d; /^# SpecialAgent Jaeger Configuration/d' "$ASENV_CONF"

    print_status "OK" "Removed JAEGER configuration"
    print_status "INFO" "Backup created: ${ASENV_CONF}.removal_backup"
else
    print_status "INFO" "No environment variables to remove"
fi

#===========================================
# STEP 5: Verify AFTER State
#===========================================
print_section "STEP 5: Verify Configuration (AFTER REMOVAL)"

echo ""
echo "=== JVM Options (SpecialAgent related) - AFTER ==="
if $ASADMIN list-jvm-options 2>/dev/null | grep -E 'javaagent.*special|sa\.|jaeger'; then
    print_status "WARN" "Some SpecialAgent options still remain!"
else
    echo "(none found)"
    print_status "OK" "All SpecialAgent JVM options removed"
fi

echo ""
echo "=== Environment Variables in asenv.conf - AFTER ==="
if grep -E "JAEGER" "$ASENV_CONF"; then
    print_status "WARN" "Some JAEGER variables still remain!"
else
    echo "(none found)"
    print_status "OK" "All JAEGER environment variables removed"
fi

ask_continue

#===========================================
# STEP 6: Restart GlassFish
#===========================================
print_section "STEP 6: Restart GlassFish Domain"

if ps aux | grep -v grep | grep -q "glassfish"; then
    echo ""
    print_status "INFO" "Stopping GlassFish domain: ${DOMAIN_NAME}"
    $ASADMIN stop-domain "$DOMAIN_NAME"

    print_status "INFO" "Waiting 5 seconds..."
    sleep 5

    print_status "INFO" "Starting GlassFish domain: ${DOMAIN_NAME}"
    $ASADMIN start-domain "$DOMAIN_NAME"

    print_status "OK" "GlassFish restarted"
else
    print_status "INFO" "GlassFish is not running. Start it manually when ready."
fi

echo ""
print_status "INFO" "Waiting 10 seconds for GlassFish to fully start..."
sleep 10

#===========================================
# STEP 7: Final Verification
#===========================================
print_section "STEP 7: Final Verification"

if ps aux | grep -v grep | grep -q "glassfish"; then
    GLASSFISH_PID=$(ps aux | grep -E "[g]lassfish" | awk '{print $2}' | head -1)
    print_status "OK" "GlassFish is RUNNING (PID: $GLASSFISH_PID)"

    echo ""
    echo "=== Verify NO SpecialAgent in Running Process ==="
    if ps aux | grep -E "[g]lassfish" | grep -q "javaagent.*specialagent"; then
        print_status "ERROR" "SpecialAgent javaagent still found in process!"
        ps aux | grep -E "[g]lassfish" | grep -o -- '-javaagent[^ ]*specialagent[^ ]*'
    else
        print_status "OK" "No SpecialAgent javaagent in process"
    fi

    echo ""
    echo "=== Verify NO sa.* Properties in Running Process ==="
    if ps aux | grep -E "[g]lassfish" | grep -q -- '-Dsa\.'; then
        print_status "ERROR" "SpecialAgent properties still found in process!"
        ps aux | grep -E "[g]lassfish" | grep -o -- '-Dsa[^ ]*'
    else
        print_status "OK" "No SpecialAgent properties in process"
    fi

    echo ""
    echo "=== Verify NO JAEGER Environment Variables in Running Process ==="
    if cat /proc/$GLASSFISH_PID/environ 2>/dev/null | tr '\0' '\n' | grep -q JAEGER; then
        print_status "ERROR" "JAEGER environment variables still found in process!"
        cat /proc/$GLASSFISH_PID/environ | tr '\0' '\n' | grep JAEGER
    else
        print_status "OK" "No JAEGER environment variables in process"
    fi
else
    print_status "INFO" "GlassFish is not running"
fi

#===========================================
# Summary
#===========================================
print_section "Removal Complete!"

echo ""
echo "=== SUMMARY ==="
echo "Backup Location: ${BACKUP_DIR}"
echo "asenv.conf backup: ${ASENV_CONF}.removal_backup"

echo ""
print_status "OK" "SpecialAgent has been completely removed from GlassFish"
print_status "INFO" "Your application should now run without tracing"

echo ""
echo "If you need to restore SpecialAgent, use the installation script:"
echo "  bash /tmp/specialagent_install.sh"
