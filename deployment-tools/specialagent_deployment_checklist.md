# SpecialAgent Instrumentation Checklist for Customer Environments

## Pre-Deployment Information Gathering

### 1. Java Environment
- [ ] **Java Version**: _______________ (Must be Java 7 or higher)
  ```bash
  java -version
  ```
- [ ] **Java Home Path**: _______________
- [ ] **JVM Type**: [ ] Oracle JDK  [ ] OpenJDK  [ ] Other: _______________

### 2. Application Server Details
- [ ] **Application Server**: [ ] GlassFish  [ ] Tomcat  [ ] JBoss  [ ] WebLogic  [ ] Other: _______________
- [ ] **Version**: _______________
- [ ] **Installation Path**: _______________
- [ ] **Domain/Instance Name**: _______________
- [ ] **Configuration File Location**: _______________
  - GlassFish: `<install>/glassfish/domains/<domain>/config/domain.xml`
  - Tomcat: `<install>/bin/catalina.sh` or `setenv.sh`

### 3. Application Information
- [ ] **Application Name**: _______________
- [ ] **Application Type**: [ ] WAR  [ ] EAR  [ ] JAR  [ ] Other: _______________
- [ ] **Uses Database**: [ ] Yes  [ ] No
- [ ] **Database Type** (if yes): [ ] PostgreSQL  [ ] MySQL  [ ] Oracle  [ ] Derby  [ ] Other: _______________
- [ ] **Static Initialization**: Does the app load JDBC drivers in static blocks? [ ] Yes  [ ] No  [ ] Unknown

### 4. Network & Infrastructure
- [ ] **Jaeger/Collector Host**: _______________
- [ ] **Jaeger Agent Port**: _______________ (default: 6831)
- [ ] **Network Connectivity Test**:
  ```bash
  telnet <jaeger-host> <port>
  # or
  nc -zv <jaeger-host> <port>
  ```
- [ ] **Firewall Rules**: UDP port 6831 open? [ ] Yes  [ ] No
- [ ] **Service Name for Tracing**: _______________

### 5. Customer Environment Constraints
- [ ] **Allowed to modify JVM options**: [ ] Yes  [ ] No
- [ ] **Allowed to modify environment variables**: [ ] Yes  [ ] No
- [ ] **Allowed to add files to server**: [ ] Yes  [ ] No
- [ ] **Requires change approval**: [ ] Yes  [ ] No
- [ ] **Maintenance window available**: [ ] Yes  [ ] No
  - **Date/Time**: _______________
- [ ] **Can restart application server**: [ ] Yes  [ ] No

### 6. Backup & Rollback Plan
- [ ] **Configuration backup location**: _______________
- [ ] **Rollback procedure documented**: [ ] Yes  [ ] No
- [ ] **Estimated downtime for rollback**: _______________ minutes

---

## Installation Steps

### Step 1: Download SpecialAgent JAR
- [ ] Download SpecialAgent 1.7.4:
  ```bash
  wget -O opentracing-specialagent-1.7.4.jar \
    "https://repo1.maven.org/maven2/io/opentracing/contrib/specialagent/opentracing-specialagent/1.7.4/opentracing-specialagent-1.7.4.jar"
  ```
- [ ] **JAR Location on Server**: _______________
- [ ] **File Permissions**:
  ```bash
  chmod 644 <jar-path>
  ```

### Step 2: Backup Current Configuration
- [ ] Backup domain.xml (or equivalent):
  ```bash
  cp domain.xml domain.xml.backup.$(date +%Y%m%d_%H%M%S)
  ```
- [ ] Backup asenv.conf (GlassFish) or setenv.sh (Tomcat):
  ```bash
  cp asenv.conf asenv.conf.backup.$(date +%Y%m%d_%H%M%S)
  ```
- [ ] **Backup Location**: _______________

### Step 3: Configure JVM Options

**For GlassFish:**
```bash
cd <glassfish>/bin

# Add javaagent
./asadmin create-jvm-options '-javaagent\:<full-path-to-jar>=verbose'

# Add SpecialAgent configuration
./asadmin create-jvm-options '-Dsa.exporter=jaeger'
./asadmin create-jvm-options '-Dsa.log.level=FINEST'
./asadmin create-jvm-options '-Dsa.log.file=/tmp/specialagent.log'

# Enable only servlet tracing (disable all others to avoid conflicts)
./asadmin create-jvm-options '-Dsa.integration.*.disable'
./asadmin create-jvm-options '-Dsa.integration.servlet.enable'

# Verify
./asadmin list-jvm-options | grep -E 'javaagent|sa\.'
```

**For Tomcat (in setenv.sh):**
```bash
CATALINA_OPTS="$CATALINA_OPTS -javaagent:<full-path-to-jar>=verbose"
CATALINA_OPTS="$CATALINA_OPTS -Dsa.exporter=jaeger"
CATALINA_OPTS="$CATALINA_OPTS -Dsa.log.level=FINEST"
CATALINA_OPTS="$CATALINA_OPTS -Dsa.log.file=/tmp/specialagent.log"
CATALINA_OPTS="$CATALINA_OPTS -Dsa.integration.*.disable"
CATALINA_OPTS="$CATALINA_OPTS -Dsa.integration.servlet.enable"
```

- [ ] JVM options added
- [ ] Configuration verified

### Step 4: Configure Jaeger Environment Variables

**For GlassFish (edit asenv.conf):**
```bash
vi <glassfish>/glassfish/config/asenv.conf

# Add at the end:
export JAEGER_SERVICE_NAME="<service-name>"
export JAEGER_AGENT_HOST="<jaeger-host>"
export JAEGER_AGENT_PORT="6831"
export JAEGER_SAMPLER_TYPE="const"
export JAEGER_SAMPLER_PARAM="1"
```

**For Tomcat (add to setenv.sh):**
```bash
export JAEGER_SERVICE_NAME="<service-name>"
export JAEGER_AGENT_HOST="<jaeger-host>"
export JAEGER_AGENT_PORT="6831"
export JAEGER_SAMPLER_TYPE="const"
export JAEGER_SAMPLER_PARAM="1"
```

- [ ] Environment variables configured
- [ ] **IMPORTANT**: Variables must have `export` keyword!

### Step 5: Restart Application Server
```bash
# GlassFish
./asadmin stop-domain <domain-name>
sleep 5
./asadmin start-domain <domain-name>

# Tomcat
./shutdown.sh
sleep 5
./startup.sh
```

- [ ] Application server stopped cleanly
- [ ] Application server started successfully
- [ ] No errors in startup logs

---

## Verification Steps

### 1. Verify SpecialAgent Loaded
```bash
# Check process arguments
ps aux | grep java | grep specialagent

# Check SpecialAgent logs
cat /tmp/specialagent.log
```

**Expected in logs:**
- [ ] "Initializing SpecialAgent"
- [ ] "Loading Trace Exporter"
- [ ] "Resolving tracer: jaeger"
- [ ] "Tracer was resolved and registered with GlobalTracer"
- [ ] "Initialized SpecialAgent in X.XXs"

**If not found:**
- [ ] Check server.log for errors
- [ ] Verify JAR path is correct
- [ ] Verify file permissions

### 2. Verify Environment Variables Loaded
```bash
# Get PID of application server
ps aux | grep <app-server> | grep -v grep | awk '{print $2}'

# Check environment (replace <PID> with actual PID)
cat /proc/<PID>/environ | tr '\0' '\n' | grep JAEGER
```

**Expected output:**
- [ ] JAEGER_SERVICE_NAME=<service-name>
- [ ] JAEGER_AGENT_HOST=<jaeger-host>
- [ ] JAEGER_AGENT_PORT=6831
- [ ] JAEGER_SAMPLER_TYPE=const
- [ ] JAEGER_SAMPLER_PARAM=1

**If not found:**
- [ ] Check if `export` keyword was used
- [ ] Verify asenv.conf or setenv.sh was edited correctly
- [ ] Restart application server again

### 3. Test Application Functionality
- [ ] Application starts without errors
- [ ] Can access homepage/login page
- [ ] Can perform basic operations (no crashes)
- [ ] Check application logs for exceptions

**If application crashes:**
- [ ] Check what integration is causing it
- [ ] May need to disable JDBC integration (already done in config above)
- [ ] Check /tmp/specialagent.log for errors

### 4. Verify Traces in Jaeger
- [ ] Open Jaeger UI: http://<jaeger-host>:<ui-port> (default: 16686)
- [ ] Service name appears in dropdown
- [ ] Can see HTTP request traces (GET, POST operations)
- [ ] Traces show: URL, HTTP method, status code, duration

**Expected trace information:**
- **Service**: <your-service-name>
- **Operation**: GET, POST, etc.
- **Tags**:
  - component: java-web-servlet
  - http.method: GET/POST
  - http.status_code: 200
  - http.url: <request-url>
  - span.kind: server

---

## Troubleshooting Guide

### Issue 1: No SpecialAgent Logs
**Symptoms:** Nothing in /tmp/specialagent.log

**Check:**
1. Verify javaagent argument in running process:
   ```bash
   ps aux | grep javaagent
   ```
2. Check if JVM options were saved:
   ```bash
   ./asadmin list-jvm-options | grep javaagent
   ```
3. Look for errors in server.log

**Solution:**
- Ensure colon is escaped: `-javaagent\:<path>` (for asadmin)
- Verify JAR file exists and is readable
- Restart application server

### Issue 2: Traces Not Appearing in Jaeger
**Symptoms:** SpecialAgent loaded but no traces in Jaeger

**Check:**
1. Environment variables loaded?
   ```bash
   cat /proc/<PID>/environ | tr '\0' '\n' | grep JAEGER
   ```
2. Network connectivity to Jaeger:
   ```bash
   nc -zv <jaeger-host> 6831
   ```
3. Check SpecialAgent logs for tracer resolution

**Solution:**
- Add `export` to environment variables
- Check firewall rules for UDP port 6831
- Verify JAEGER_AGENT_HOST is correct
- Restart application server

### Issue 3: Application Crashes/Errors
**Symptoms:** "NoClassDefFoundError", "Filter execution threw an exception"

**Check:**
1. Which integration is causing it?
   ```bash
   grep -i "exception" /tmp/specialagent.log
   ```
2. Is it JDBC-related?

**Solution:**
- JDBC integration conflicts with static driver loading
- Already disabled with `-Dsa.integration.*.disable` and `-Dsa.integration.servlet.enable`
- Only HTTP servlet tracing will work (no database tracing)

### Issue 4: Performance Issues
**Symptoms:** Application slower than normal

**Check:**
1. Reduce log level:
   ```bash
   ./asadmin delete-jvm-options '-Dsa.log.level=FINEST'
   ./asadmin create-jvm-options '-Dsa.log.level=WARNING'
   ```
2. Check if too many integrations enabled

**Solution:**
- Keep only servlet integration enabled
- Disable verbose logging after initial setup
- Adjust sampling rate if needed (JAEGER_SAMPLER_PARAM=0.1 for 10%)

---

## Rollback Procedure

### Complete Rollback (Remove All Tracing)

**Step 1: Remove JVM Options**
```bash
cd <glassfish>/bin

./asadmin delete-jvm-options '-javaagent\:<path-to-jar>=verbose'
./asadmin delete-jvm-options '-Dsa.exporter=jaeger'
./asadmin delete-jvm-options '-Dsa.log.level=FINEST'
./asadmin delete-jvm-options '-Dsa.log.file=/tmp/specialagent.log'
./asadmin delete-jvm-options '-Dsa.integration.*.disable'
./asadmin delete-jvm-options '-Dsa.integration.servlet.enable'
```

**Step 2: Restore Configuration Backup**
```bash
cp <backup-file> asenv.conf
# or manually remove JAEGER_* lines from asenv.conf
```

**Step 3: Restart Application Server**
```bash
./asadmin stop-domain <domain-name>
sleep 5
./asadmin start-domain <domain-name>
```

**Step 4: Verify Removal**
```bash
./asadmin list-jvm-options | grep -E 'javaagent|sa\.'
# Should return nothing
```

- [ ] All SpecialAgent configuration removed
- [ ] Application running normally
- [ ] No traces being sent to Jaeger

---

## Known Limitations (Java 7 + SpecialAgent 1.7.4)

### What Works
✓ HTTP request tracing (servlet layer)
✓ Request URLs, methods, status codes, durations
✓ Service identification in Jaeger
✓ No code changes required

### What Doesn't Work
✗ **Database (JDBC) tracing** - Conflicts with static JDBC driver initialization
✗ Message queues (JMS, Kafka) - May have similar issues
✗ Some integrations may conflict with Java 7

### Workarounds
- For database visibility: Manual instrumentation or upgrade to Java 8+ with OpenTelemetry
- For other integrations: Test individually in non-production first

---

## Post-Deployment Checklist

- [ ] Configuration documented in customer environment docs
- [ ] Backup files stored in secure location
- [ ] Rollback procedure tested
- [ ] Customer trained on viewing traces in Jaeger
- [ ] Monitoring set up for SpecialAgent logs
- [ ] Performance baseline established
- [ ] Escalation path defined for issues

---

## Support Contacts

**Internal Team:**
- Name: _______________
- Email: _______________
- Phone: _______________

**Customer Contact:**
- Name: _______________
- Email: _______________
- Phone: _______________

**Maintenance Window:**
- Date: _______________
- Time: _______________
- Duration: _______________

---

## Notes & Observations

Use this section to document customer-specific details:

_______________________________________________
_______________________________________________
_______________________________________________
_______________________________________________
_______________________________________________
