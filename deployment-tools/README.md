# SpecialAgent Deployment Tools

This folder contains scripts and documentation for deploying SpecialAgent (OpenTracing instrumentation) to customer environments.

## 📁 Files

### Scripts

1. **specialagent_install.sh**
   - Installs SpecialAgent with Jaeger tracing on GlassFish
   - Shows before/after configuration state
   - Creates automatic backups
   - Verifies installation success

2. **specialagent_remove.sh**
   - Completely removes SpecialAgent configuration
   - Shows before/after removal state
   - Creates backups before removal
   - Verifies complete removal

3. **specialagent_status.sh**
   - Check current SpecialAgent configuration status
   - **Makes NO changes** - safe to run anytime
   - Shows if agent is configured and active
   - Checks log files for initialization

### Documentation

4. **specialagent_deployment_checklist.md**
   - Complete checklist for customer deployments
   - Pre-deployment information gathering
   - Step-by-step installation guide
   - Troubleshooting guide
   - Rollback procedures

## 🚀 Quick Start

### For Customer Deployments

1. **Before visiting customer site:**
   - Review `specialagent_deployment_checklist.md`
   - Gather required information (Java version, app server, Jaeger host, etc.)

2. **At customer site:**
   ```bash
   # Check current status
   bash specialagent_status.sh

   # Install SpecialAgent
   bash specialagent_install.sh

   # Verify installation
   bash specialagent_status.sh
   ```

3. **If removal needed:**
   ```bash
   bash specialagent_remove.sh
   ```

## ⚙️ Configuration

Edit these variables at the top of each script before running:

```bash
GLASSFISH_HOME="${HOME}/phis/glassfish4"
DOMAIN_NAME="domain1"
SPECIALAGENT_JAR="/home/origin/java_agent/opentracing-specialagent-1.7.4.jar"
JAEGER_HOST="192.168.200.247"
JAEGER_PORT="6831"
SERVICE_NAME="PHIS"
```

## ✅ What Works

- ✓ HTTP request tracing (GET, POST, etc.)
- ✓ Service identification in Jaeger
- ✓ Request URLs, methods, status codes, durations
- ✓ Java 7 compatible
- ✓ No application code changes required

## ❌ Known Limitations

- ✗ **JDBC/Database tracing** - Conflicts with static driver initialization
- ✗ Requires Java 7+ (SpecialAgent is deprecated, use OpenTelemetry for Java 8+)

## 🔍 Troubleshooting

If traces don't appear in Jaeger:

1. Check status:
   ```bash
   bash specialagent_status.sh
   ```

2. Check log file:
   ```bash
   tail -f /tmp/specialagent.log
   ```

3. Verify environment variables are exported:
   ```bash
   # Find GlassFish PID
   ps aux | grep glassfish | grep -v grep

   # Check env vars (replace <PID>)
   cat /proc/<PID>/environ | tr '\0' '\n' | grep JAEGER
   ```

4. Test Jaeger connectivity:
   ```bash
   nc -zv <jaeger-host> 6831
   ```

## 📋 Pre-Deployment Checklist

Before running scripts in customer environment, verify:

- [ ] Java version is 7 or higher
- [ ] SpecialAgent JAR downloaded and accessible
- [ ] Jaeger agent host/port confirmed
- [ ] Network connectivity to Jaeger agent (UDP port 6831)
- [ ] GlassFish admin credentials available
- [ ] Maintenance window scheduled
- [ ] Rollback plan documented

## 📞 Support

For issues or questions:
- Check the deployment checklist troubleshooting section
- Review SpecialAgent logs at `/tmp/specialagent.log`
- Check GlassFish server.log for errors

## 📚 Additional Resources

- [SpecialAgent GitHub](https://github.com/opentracing-contrib/java-specialagent)
- [Jaeger Documentation](https://www.jaegertracing.io/docs/)
- [GlassFish Documentation](https://javaee.github.io/glassfish/)

---

**Note:** SpecialAgent is deprecated. For new deployments with Java 8+, consider migrating to [OpenTelemetry Java Instrumentation](https://github.com/open-telemetry/opentelemetry-java-instrumentation).
