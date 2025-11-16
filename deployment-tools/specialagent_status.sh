#!/bin/bash
#
# SpecialAgent Status Check Script
# Check current SpecialAgent configuration without making any changes
#

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
GLASSFISH_HOME="${HOME}/phis/glassfish4"
DOMAIN_NAME="domain1"
ASADMIN="${GLASSFISH_HOME}/bin/asadmin"
ASENV_CONF="${GLASSFISH_HOME}/glassfish/config/asenv.conf"

echo -e "${BLUE}=============================================${NC}"
echo -e "${BLUE}SpecialAgent Status Check${NC}"
echo -e "${BLUE}=============================================${NC}"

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
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

#===========================================
# Check 1: GlassFish Status
#===========================================
print_section "1. GlassFish Status"

if ps aux | grep -v grep | grep -q "glassfish"; then
    GLASSFISH_PID=$(ps aux | grep -E "[g]lassfish" | awk '{print $2}' | head -1)
    print_status "OK" "GlassFish is RUNNING (PID: $GLASSFISH_PID)"
    GLASSFISH_RUNNING=true
else
    print_status "WARN" "GlassFish is NOT RUNNING"
    GLASSFISH_RUNNING=false
fi

#===========================================
# Check 2: JVM Options Configuration
#===========================================
print_section "2. JVM Options Configuration"

echo ""
if $ASADMIN list-jvm-options 2>/dev/null | grep -E 'javaagent.*special|sa\.|jaeger' > /tmp/jvm_status_check.txt; then
    JVM_COUNT=$(wc -l < /tmp/jvm_status_check.txt)
    print_status "OK" "Found $JVM_COUNT SpecialAgent JVM options configured"
    echo ""
    cat /tmp/jvm_status_check.txt
    SPECIALAGENT_CONFIGURED=true
else
    print_status "WARN" "No SpecialAgent JVM options configured"
    SPECIALAGENT_CONFIGURED=false
fi

#===========================================
# Check 3: Environment Variables
#===========================================
print_section "3. Environment Variables in asenv.conf"

echo ""
if grep -E "JAEGER" "$ASENV_CONF" > /tmp/asenv_status_check.txt 2>/dev/null; then
    JAEGER_COUNT=$(grep -c "^export JAEGER" /tmp/asenv_status_check.txt 2>/dev/null || echo 0)
    print_status "OK" "Found JAEGER environment variables in asenv.conf"
    echo ""
    cat /tmp/asenv_status_check.txt
    echo ""
    if [ "$JAEGER_COUNT" -ge 5 ]; then
        print_status "OK" "All 5 JAEGER variables have 'export' keyword"
    else
        print_status "ERROR" "Only $JAEGER_COUNT JAEGER variables have 'export' keyword (expected: 5)"
    fi
    JAEGER_CONFIGURED=true
else
    print_status "WARN" "No JAEGER environment variables configured"
    JAEGER_CONFIGURED=false
fi

#===========================================
# Check 4: Running Process Status
#===========================================
if [ "$GLASSFISH_RUNNING" = true ]; then
    print_section "4. Running Process Status"

    echo ""
    echo "PID: $GLASSFISH_PID"

    echo ""
    echo "--- javaagent in Process Arguments ---"
    if ps aux | grep -E "[g]lassfish" | grep -q "javaagent.*specialagent"; then
        ps aux | grep -E "[g]lassfish" | grep -o -- '-javaagent[^ ]*specialagent[^ ]*'
        print_status "OK" "SpecialAgent javaagent is ACTIVE in running process"
        AGENT_ACTIVE=true
    else
        print_status "ERROR" "SpecialAgent javaagent NOT found in running process"
        AGENT_ACTIVE=false
    fi

    echo ""
    echo "--- sa.* Properties in Process Arguments ---"
    if ps aux | grep -E "[g]lassfish" | grep -q -- '-Dsa\.'; then
        ps aux | grep -E "[g]lassfish" | grep -o -- '-Dsa[^ ]*' | head -10
        print_status "OK" "SpecialAgent properties are ACTIVE in running process"
        PROPS_ACTIVE=true
    else
        print_status "ERROR" "SpecialAgent properties NOT found in running process"
        PROPS_ACTIVE=false
    fi

    echo ""
    echo "--- JAEGER Environment Variables in Process ---"
    if cat /proc/$GLASSFISH_PID/environ 2>/dev/null | tr '\0' '\n' | grep -q JAEGER; then
        cat /proc/$GLASSFISH_PID/environ | tr '\0' '\n' | grep JAEGER
        print_status "OK" "JAEGER environment variables are LOADED in running process"
        JAEGER_ACTIVE=true
    else
        print_status "ERROR" "JAEGER environment variables NOT found in running process"
        JAEGER_ACTIVE=false
    fi
fi

#===========================================
# Check 5: SpecialAgent Log File
#===========================================
print_section "5. SpecialAgent Log File"

# Try to find log file location from JVM options
LOG_FILE=$(grep "sa.log.file" /tmp/jvm_status_check.txt 2>/dev/null | sed 's/.*-Dsa.log.file=//' || echo "/tmp/specialagent.log")

echo ""
echo "Expected log file: $LOG_FILE"

if [ -f "$LOG_FILE" ]; then
    LOG_SIZE=$(ls -lh "$LOG_FILE" | awk '{print $5}')
    LOG_MODIFIED=$(ls -l "$LOG_FILE" | awk '{print $6, $7, $8}')
    print_status "OK" "Log file exists (Size: $LOG_SIZE, Modified: $LOG_MODIFIED)"

    echo ""
    echo "--- Checking for Key Messages ---"

    if grep -q "Initializing SpecialAgent" "$LOG_FILE"; then
        print_status "OK" "SpecialAgent initialization started"
    else
        print_status "ERROR" "SpecialAgent initialization message not found"
    fi

    if grep -q "Initialized SpecialAgent" "$LOG_FILE"; then
        INIT_TIME=$(grep "Initialized SpecialAgent" "$LOG_FILE" | tail -1)
        print_status "OK" "$INIT_TIME"
    else
        print_status "WARN" "SpecialAgent initialization not completed"
    fi

    if grep -q "Resolving tracer: jaeger" "$LOG_FILE"; then
        print_status "OK" "Jaeger tracer resolution started"
    else
        print_status "ERROR" "Jaeger tracer resolution message not found"
    fi

    if grep -q "Tracer was resolved and registered" "$LOG_FILE"; then
        print_status "OK" "Jaeger tracer successfully registered with GlobalTracer"
    else
        print_status "ERROR" "Jaeger tracer NOT registered"
    fi

    if grep -q "ERROR\|Exception" "$LOG_FILE"; then
        print_status "WARN" "Errors found in log file (check details below)"
        echo ""
        echo "--- Recent Errors ---"
        grep -i "ERROR\|Exception" "$LOG_FILE" | tail -5
    else
        print_status "OK" "No errors found in log file"
    fi

    echo ""
    echo "--- Last 10 Lines of Log ---"
    tail -10 "$LOG_FILE"
else
    print_status "ERROR" "Log file does not exist: $LOG_FILE"
fi

#===========================================
# Summary
#===========================================
print_section "Summary"

echo ""
echo "Configuration Status:"
echo "---------------------"
if [ "$SPECIALAGENT_CONFIGURED" = true ]; then
    print_status "OK" "JVM Options: CONFIGURED"
else
    print_status "ERROR" "JVM Options: NOT CONFIGURED"
fi

if [ "$JAEGER_CONFIGURED" = true ]; then
    print_status "OK" "Environment Variables: CONFIGURED"
else
    print_status "ERROR" "Environment Variables: NOT CONFIGURED"
fi

if [ "$GLASSFISH_RUNNING" = true ]; then
    echo ""
    echo "Runtime Status:"
    echo "---------------"
    if [ "$AGENT_ACTIVE" = true ]; then
        print_status "OK" "Agent Active: YES"
    else
        print_status "ERROR" "Agent Active: NO (restart required)"
    fi

    if [ "$PROPS_ACTIVE" = true ]; then
        print_status "OK" "Properties Active: YES"
    else
        print_status "ERROR" "Properties Active: NO (restart required)"
    fi

    if [ "$JAEGER_ACTIVE" = true ]; then
        print_status "OK" "JAEGER Env Vars Active: YES"
    else
        print_status "ERROR" "JAEGER Env Vars Active: NO (restart required)"
    fi
fi

echo ""
echo "Overall Status:"
echo "---------------"
if [ "$SPECIALAGENT_CONFIGURED" = true ] && [ "$JAEGER_CONFIGURED" = true ]; then
    if [ "$GLASSFISH_RUNNING" = true ]; then
        if [ "$AGENT_ACTIVE" = true ] && [ "$PROPS_ACTIVE" = true ] && [ "$JAEGER_ACTIVE" = true ]; then
            print_status "OK" "SpecialAgent is FULLY OPERATIONAL"
        else
            print_status "WARN" "Configuration exists but NOT ACTIVE - RESTART GlassFish"
        fi
    else
        print_status "WARN" "Configuration exists but GlassFish is STOPPED"
    fi
else
    print_status "ERROR" "SpecialAgent NOT CONFIGURED"
fi

echo ""
print_status "INFO" "Status check complete"
