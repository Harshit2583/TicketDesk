# =============================================================================
# TicketDesk Backend Multi-Stage Dockerfile
# =============================================================================
# Stage 1 (builder): Compiles the Java application and builds the executable JAR
# using Maven + full JDK 17. Nothing from this stage except the final JAR enters
# the runtime image, keeping the production container small and free of build tools.
#
# Stage 2 (runtime): Uses a minimal Alpine-based JRE 17 image with NO compiler
# (javac), NO Maven, and NO source code. Runs as a dedicated non-root user.
# =============================================================================

# -----------------------------------------------------------------------------
# Stage 1: Build Stage (JDK + Maven)
# -----------------------------------------------------------------------------
FROM maven:3.9.9-eclipse-temurin-17-alpine AS builder

WORKDIR /build

# Copy pom.xml first and download dependencies so Docker caches the Maven layer.
# Changing source code later won't re-download dependencies, speeding up CI builds.
COPY pom.xml .
RUN mvn -B -ntp dependency:go-offline

# Copy application source and compile the Spring Boot fat JAR.
# Tests are gated in the CI pipeline (`mvn test`) prior to Docker image build,
# so we pass -DskipTests here to avoid running them twice.
COPY src ./src
RUN mvn -B -ntp clean package -DskipTests

# -----------------------------------------------------------------------------
# Stage 2: Runtime Stage (Minimal JRE only, non-root)
# -----------------------------------------------------------------------------
FROM eclipse-temurin:17-jre-alpine AS runtime

# Install wget (for container health check) and tzdata, then upgrade base packages
# to pick up latest OS security patches without leaving apk cache behind.
RUN apk update && apk upgrade --no-cache \
    && apk add --no-cache wget ca-certificates

# Create a dedicated system group and non-root user (UID/GID 10001).
# If a vulnerability ever allows code execution inside the container,
# the attacker does NOT have root privileges.
RUN addgroup -S -g 10001 appgroup \
    && adduser -S -u 10001 -G appgroup -h /app -s /sbin/nologin appuser

WORKDIR /app

# Copy only the compiled JAR from the builder stage and give ownership to appuser.
# Changing ownership at copy time avoids an extra layer duplicating the JAR size.
COPY --from=builder --chown=appuser:appgroup /build/target/ticketdesk-backend.jar /app/app.jar

# Switch to the non-root user for all subsequent instructions and runtime execution.
USER appuser:appgroup

# Inform Docker/ECS which port Spring Boot listens on (matches server.port=8080).
EXPOSE 8080

# Container-level health check targeting the same endpoint as the ALB health check.
# If this returns non-200 repeatedly, orchestrators mark the container unhealthy.
HEALTHCHECK --interval=30s --timeout=5s --start-period=45s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1:8080/api/health || exit 1

# Container-aware JVM flags:
# - UseContainerSupport + MaxRAMPercentage=75.0 ensures the heap respects ECS
#   task memory limits instead of sizing off the underlying host RAM.
# - ExitOnOutOfMemoryError lets ECS restart the task cleanly instead of hanging.
# - Using exec-form JSON array ensures SIGTERM reaches Java directly so Spring
#   Boot's graceful shutdown (`server.shutdown=graceful`) completes in-flight requests.
ENTRYPOINT ["java", \
    "-XX:+UseContainerSupport", \
    "-XX:MaxRAMPercentage=75.0", \
    "-XX:+ExitOnOutOfMemoryError", \
    "-Djava.security.egd=file:/dev/./urandom", \
    "-jar", "/app/app.jar"]
