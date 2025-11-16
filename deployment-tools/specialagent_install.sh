#!/bin/bash
#
# SpecialAgent Installation Script with Before/After Status Checks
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
SPECIALAGENT_JAR="/home/origin/java_agent/opentracing-specialagent-1.7.4.jar"
JAEGER_HOST="192.168.200.247"
JAEGER_PORT="6831"
SERVICE_NAME="PHIS"
LOG_FILE="/tmp/specialagent.log"

# Derived paths
ASADMIN="${GLASSFISH_HOME}/bin/asadmin"
ASENV_CONF="${GLASSFISH_HOME}/glassfish/config/asenv.conf"
DOMAIN_XML="${GLASSFISH_HOME}/glassfish/domains/${DOMAIN_NAME}/config/domain.xml"

echo -e "${BLUE}=============================================${NC}"
echo -e "${BLUE}SpecialAgent Installation Script${NC}"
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

# Function to print section header
print_section() {
    echo ""
    echo -e "${BLUE}--- $1 ---${NC}"
}

# Function to pause and ask user to continue
ask_continue() {
    echo ""
    read -p "Continue? (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Installation cancelled."
        exit 0
    fi
}

#===========================================
# STEP 1: Pre-installation Checks
#===========================================
print_section "STEP 1: Pre-installation Checks"

# Check if SpecialAgent JAR exists
if [ -f "$SPECIALAGENT_JAR" ]; then
    print_status "OK" "SpecialAgent JAR found: $SPECIALAGENT_JAR"
    ls -lh "$SPECIALAGENT_JAR"
else
    print_status "ERROR" "SpecialAgent JAR not found: $SPECIALAGENT_JAR"
    exit 1
fi

# Check if asadmin exists
if [ -f "$ASADMIN" ]; then
    print_status "OK" "asadmin found: $ASADMIN"
else
    print_status "ERROR" "asadmin not found: $ASADMIN"
    exit 1
fi

# Check if asenv.conf exists
if [ -f "$ASENV_CONF" ]; then
    print_status "OK" "asenv.conf found: $ASENV_CONF"
else
    print_status "ERROR" "asenv.conf not found: $ASENV_CONF"
    exit 1
fi

# Check GlassFish status
if ps aux | grep -v grep | grep -q "glassfish"; then
    print_status "WARN" "GlassFish is currently RUNNING"
    GLASSFISH_RUNNING=true
else
    print_status "INFO" "GlassFish is currently STOPPED"
    GLASSFISH_RUNNING=false
fi

# Test Jaeger connectivity
print_status "INFO" "Testing Jaeger connectivity to ${JAEGER_HOST}:${JAEGER_PORT}..."
if command -v nc &> /dev/null; then
    if nc -zv -w 5 "$JAEGER_HOST" "$JAEGER_PORT" 2>&1 | grep -q "succeeded"; then
        print_status "OK" "Jaeger agent is reachable"
    else
        print_status "WARN" "Cannot reach Jaeger agent (may be normal if agent not running yet)"
    fi
elif command -v telnet &> /dev/null; then
    timeout 5 telnet "$JAEGER_HOST" "$JAEGER_PORT" 2>&1 | grep -q "Connected" && \
        print_status "OK" "Jaeger agent is reachable" || \
        print_status "WARN" "Cannot reach Jaeger agent (may be normal if agent not running yet)"
else
    print_status "INFO" "nc/telnet not available, skipping connectivity test"
fi

ask_continue

#===========================================
# STEP 2: Capture BEFORE State
#===========================================
print_section "STEP 2: Capture Current Configuration (BEFORE)"

echo ""
echo "=== Current JVM Options (SpecialAgent related) ==="
if $ASADMIN list-jvm-options 2>/dev/null | grep -E 'javaagent.*special|sa\.|jaeger' > /tmp/jvm_options_before.txt; then
    cat /tmp/jvm_options_before.txt
    print_status "WARN" "SpecialAgent JVM options ALREADY EXIST"
    SPECIALAGENT_EXISTS=true
else
    echo "(none found)"
    print_status "INFO" "No SpecialAgent JVM options found"
    SPECIALAGENT_EXISTS=false
fi

echo ""
echo "=== Current Environment Variables (JAEGER) in asenv.conf ==="
if grep -E "JAEGER" "$ASENV_CONF" > /tmp/asenv_before.txt 2>/dev/null; then
    cat /tmp/asenv_before.txt
    print_status "WARN" "JAEGER environment variables ALREADY EXIST"
    JAEGER_EXISTS=true
else
    echo "(none found)"
    print_status "INFO" "No JAEGER environment variables found"
    JAEGER_EXISTS=false
fi

echo ""
echo "=== Current Running Process (if GlassFish is running) ==="
if [ "$GLASSFISH_RUNNING" = true ]; then
    GLASSFISH_PID=$(ps aux | grep -E "[g]lassfish" | awk '{print $2}' | head -1)
    echo "GlassFish PID: $GLASSFISH_PID"

    echo ""
    echo "Current process arguments (SpecialAgent related):"
    ps aux | grep -E "[g]lassfish" | grep -o -- '-javaagent[^ ]*' | head -3 || echo "(none)"
    ps aux | grep -E "[g]lassfish" | grep -o -- '-Dsa[^ ]*' | head -5 || echo "(none)"

    echo ""
    echo "Current environment variables in running process:"
    cat /proc/$GLASSFISH_PID/environ 2>/dev/null | tr '\0' '\n' | grep JAEGER || echo "(none)"
fi

ask_continue

#===========================================
# STEP 3: Backup Configuration
#===========================================
print_section "STEP 3: Backup Current Configuration"

BACKUP_DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="/tmp/specialagent_backup_${BACKUP_DATE}"
mkdir -p "$BACKUP_DIR"

# Backup asenv.conf
cp "$ASENV_CONF" "${BACKUP_DIR}/asenv.conf.backup"
print_status "OK" "Backed up asenv.conf to ${BACKUP_DIR}/asenv.conf.backup"

# Backup domain.xml
if [ -f "$DOMAIN_XML" ]; then
    cp "$DOMAIN_XML" "${BACKUP_DIR}/domain.xml.backup"
    print_status "OK" "Backed up domain.xml to ${BACKUP_DIR}/domain.xml.backup"
fi

# Save current JVM options list
$ASADMIN list-jvm-options > "${BACKUP_DIR}/jvm_options_full.txt" 2>/dev/null || true
print_status "OK" "Backed up all JVM options to ${BACKUP_DIR}/jvm_options_full.txt"

echo ""
print_status "INFO" "All backups saved to: ${BACKUP_DIR}"

ask_continue

#===========================================
# STEP 4: Install SpecialAgent JVM Options
#===========================================
print_section "STEP 4: Configure SpecialAgent JVM Options"

echo ""
if [ "$SPECIALAGENT_EXISTS" = true ]; then
    print_status "WARN" "SpecialAgent options already exist. Remove existing first? (y/n)"
    read -p "> " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_status "INFO" "Removing existing SpecialAgent options..."
        while IFS= read -r option; do
            # Remove the leading dash for asadmin
            clean_option=$(echo "$option" | sed 's/^-//')
            $ASADMIN delete-jvm-options "-${clean_option}" 2>/dev/null || true
        done < /tmp/jvm_options_before.txt
        print_status "OK" "Removed existing options"
    else
        print_status "INFO" "Skipping JVM options installation"
        JVM_SKIPPED=true
    fi
fi

if [ "$JVM_SKIPPED" != true ]; then
    echo ""
    print_status "INFO" "Adding SpecialAgent JVM options..."

    # Add javaagent
    $ASADMIN create-jvm-options "-javaagent\:${SPECIALAGENT_JAR}=verbose"
    print_status "OK" "Added: -javaagent:${SPECIALAGENT_JAR}=verbose"

    # Add SpecialAgent configuration
    $ASADMIN create-jvm-options '-Dsa.exporter=jaeger'
    print_status "OK" "Added: -Dsa.exporter=jaeger"

    $ASADMIN create-jvm-options '-Dsa.log.level=FINEST'
    print_status "OK" "Added: -Dsa.log.level=FINEST"

    $ASADMIN create-jvm-options "-Dsa.log.file=${LOG_FILE}"
    print_status "OK" "Added: -Dsa.log.file=${LOG_FILE}"

    # Disable all integrations except servlet
    $ASADMIN create-jvm-options '-Dsa.integration.*.disable'
    print_status "OK" "Added: -Dsa.integration.*.disable"

    $ASADMIN create-jvm-options '-Dsa.integration.servlet.enable'
    print_status "OK" "Added: -Dsa.integration.servlet.enable"
fi

ask_continue

#===========================================
# STEP 5: Configure Environment Variables
#===========================================
print_section "STEP 5: Configure JAEGER Environment Variables"

echo ""
if [ "$JAEGER_EXISTS" = true ]; then
    print_status "WARN" "JAEGER environment variables already exist in asenv.conf"
    print_status "INFO" "Remove and re-add them? (y/n)"
    read -p "> " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_status "INFO" "Removing existing JAEGER configuration..."
        sed -i.bak '/JAEGER_SERVICE_NAME/d; /JAEGER_AGENT_HOST/d; /JAEGER_AGENT_PORT/d; /JAEGER_SAMPLER_TYPE/d; /JAEGER_SAMPLER_PARAM/d; /^export JAEGER/d' "$ASENV_CONF"
        print_status "OK" "Removed existing JAEGER configuration"
    else
        print_status "INFO" "Skipping environment variables configuration"
        ENV_SKIPPED=true
    fi
fi

if [ "$ENV_SKIPPED" != true ]; then
    echo ""
    print_status "INFO" "Adding JAEGER environment variables to asenv.conf..."

    cat >> "$ASENV_CONF" << EOF

# SpecialAgent Jaeger Configuration - Added $(date)
export JAEGER_SERVICE_NAME="${SERVICE_NAME}"
export JAEGER_AGENT_HOST="${JAEGER_HOST}"
export JAEGER_AGENT_PORT="${JAEGER_PORT}"
export JAEGER_SAMPLER_TYPE="const"
export JAEGER_SAMPLER_PARAM="1"
EOF

    print_status "OK" "Added JAEGER environment variables with export"
fi

ask_continue

#===========================================
# STEP 6: Verify AFTER State
#===========================================
print_section "STEP 6: Verify Configuration (AFTER)"

echo ""
echo "=== JVM Options (SpecialAgent related) - AFTER ==="
$ASADMIN list-jvm-options 2>/dev/null | grep -E 'javaagent.*special|sa\.' | tee /tmp/jvm_options_after.txt
print_status "OK" "JVM options configured"

echo ""
echo "=== Environment Variables in asenv.conf - AFTER ==="
grep -E "JAEGER" "$ASENV_CONF" | tee /tmp/asenv_after.txt
print_status "OK" "Environment variables configured"

echo ""
echo "=== Verification Checklist ==="
JVM_COUNT=$(grep -c "sa\." /tmp/jvm_options_after.txt 2>/dev/null || echo 0)
JAEGER_COUNT=$(grep -c "JAEGER" /tmp/asenv_after.txt 2>/dev/null || echo 0)

if [ "$JVM_COUNT" -ge 5 ]; then
    print_status "OK" "Found $JVM_COUNT SpecialAgent JVM options (expected: 6)"
else
    print_status "ERROR" "Found only $JVM_COUNT SpecialAgent JVM options (expected: 6)"
fi

if [ "$JAEGER_COUNT" -ge 5 ]; then
    print_status "OK" "Found $JAEGER_COUNT JAEGER environment variables (expected: 5)"
else
    print_status "ERROR" "Found only $JAEGER_COUNT JAEGER environment variables (expected: 5)"
fi

# Check for export keyword
if grep -q "^export JAEGER" "$ASENV_CONF"; then
    print_status "OK" "Environment variables have 'export' keyword"
else
    print_status "ERROR" "Environment variables missing 'export' keyword!"
fi

ask_continue

#===========================================
# STEP 7: Restart GlassFish
#===========================================
print_section "STEP 7: Restart GlassFish Domain"

echo ""
if [ "$GLASSFISH_RUNNING" = true ]; then
    print_status "INFO" "Stopping GlassFish domain: ${DOMAIN_NAME}"
    $ASADMIN stop-domain "$DOMAIN_NAME"

    print_status "INFO" "Waiting 5 seconds..."
    sleep 5

    print_status "INFO" "Starting GlassFish domain: ${DOMAIN_NAME}"
    $ASADMIN start-domain "$DOMAIN_NAME"

    print_status "OK" "GlassFish restarted"
else
    print_status "WARN" "GlassFish was not running. Start it now? (y/n)"
    read -p "> " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        $ASADMIN start-domain "$DOMAIN_NAME"
        print_status "OK" "GlassFish started"
    else
        print_status "INFO" "Skipped GlassFish startup"
    fi
fi

echo ""
print_status "INFO" "Waiting 10 seconds for GlassFish to fully start..."
sleep 10

#===========================================
# STEP 8: Post-Installation Verification
#===========================================
print_section "STEP 8: Post-Installation Verification"

echo ""
echo "=== GlassFish Process Status ==="
if ps aux | grep -v grep | grep -q "glassfish"; then
    GLASSFISH_PID=$(ps aux | grep -E "[g]lassfish" | awk '{print $2}' | head -1)
    print_status "OK" "GlassFish is RUNNING (PID: $GLASSFISH_PID)"

    echo ""
    echo "=== Verify javaagent in Running Process ==="
    if ps aux | grep -E "[g]lassfish" | grep -q "javaagent.*specialagent"; then
        ps aux | grep -E "[g]lassfish" | grep -o -- '-javaagent[^ ]*specialagent[^ ]*'
        print_status "OK" "SpecialAgent javaagent is active in process"
    else
        print_status "ERROR" "SpecialAgent javaagent NOT found in running process!"
    fi

    echo ""
    echo "=== Verify sa.* Properties in Running Process ==="
    if ps aux | grep -E "[g]lassfish" | grep -q -- '-Dsa\.'; then
        ps aux | grep -E "[g]lassfish" | grep -o -- '-Dsa[^ ]*' | head -10
        print_status "OK" "SpecialAgent properties are active in process"
    else
        print_status "ERROR" "SpecialAgent properties NOT found in running process!"
    fi

    echo ""
    echo "=== Verify JAEGER Environment Variables in Running Process ==="
    if cat /proc/$GLASSFISH_PID/environ 2>/dev/null | tr '\0' '\n' | grep -q JAEGER; then
        cat /proc/$GLASSFISH_PID/environ | tr '\0' '\n' | grep JAEGER
        print_status "OK" "JAEGER environment variables are loaded in process"
    else
        print_status "ERROR" "JAEGER environment variables NOT found in running process!"
    fi

else
    print_status "ERROR" "GlassFish is NOT RUNNING!"
fi

echo ""
echo "=== Check SpecialAgent Log File ==="
if [ -f "$LOG_FILE" ]; then
    print_status "OK" "SpecialAgent log file exists: $LOG_FILE"
    echo ""
    echo "Last 20 lines of log:"
    tail -20 "$LOG_FILE"

    echo ""
    if grep -q "Initialized SpecialAgent" "$LOG_FILE"; then
        print_status "OK" "SpecialAgent initialized successfully!"
    else
        print_status "WARN" "SpecialAgent initialization message not found yet (may still be loading)"
    fi

    if grep -q "Tracer was resolved and registered" "$LOG_FILE"; then
        print_status "OK" "Jaeger tracer registered successfully!"
    else
        print_status "WARN" "Jaeger tracer registration not confirmed yet"
    fi
else
    print_status "WARN" "SpecialAgent log file not created yet: $LOG_FILE"
    print_status "INFO" "This is normal if GlassFish just started. Wait 30 seconds and check again."
fi

#===========================================
# STEP 9: Summary
#===========================================
print_section "Installation Complete!"

echo ""
echo "=== SUMMARY ==="
echo "Backup Location: ${BACKUP_DIR}"
echo "SpecialAgent JAR: ${SPECIALAGENT_JAR}"
echo "Service Name: ${SERVICE_NAME}"
echo "Jaeger Agent: ${JAEGER_HOST}:${JAEGER_PORT}"
echo "Log File: ${LOG_FILE}"

echo ""
echo "=== NEXT STEPS ==="
echo "1. Wait 30-60 seconds for SpecialAgent to fully initialize"
echo "2. Check the log file:"
echo "   tail -f ${LOG_FILE}"
echo ""
echo "3. Access your application and perform some operations"
echo ""
echo "4. Check Jaeger UI for traces:"
echo "   - Look for service: ${SERVICE_NAME}"
echo "   - Should see HTTP GET/POST operations"
echo ""
echo "5. If no traces appear, run diagnostics:"
echo "   bash /tmp/diagnose_specialagent.sh"

echo ""
echo "=== ROLLBACK INSTRUCTIONS ==="
echo "If you need to rollback:"
echo "1. Restore backups:"
echo "   cp ${BACKUP_DIR}/asenv.conf.backup ${ASENV_CONF}"
echo "   cp ${BACKUP_DIR}/domain.xml.backup ${DOMAIN_XML}"
echo ""
echo "2. Or use the removal script:"
echo "   bash /tmp/specialagent_remove.sh"

echo ""
print_status "OK" "Installation script completed!"
