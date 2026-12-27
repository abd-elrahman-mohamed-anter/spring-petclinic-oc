# DevSecOps Implementation Guide

## 1. Introduction

This document explains how I added security checks and automation to the Spring PetClinic project using GitHub Actions.

The main goal was to make sure the application is tested and scanned before its Docker image gets published.

I wanted to keep the pipeline relatively lightweight while covering different areas of application security.

The current implementation focuses on CI and image publishing. Deployment and monitoring will be covered separately.

## 2. Pipeline Overview

The current workflow looks like this:

```text
Developer pushes code
        |
        v
GitHub Actions
        |
        v
Source Code Security
  - Gitleaks
  - Semgrep
        |
        v
Build and Test
  - Maven
  - Unit and Integration Tests
        |
        v
Docker Image Build
        |
        v
Application Startup
        |
        v
OWASP ZAP Baseline Scan
        |
        v
Grype Image Scan
        |
        v
Docker Hub
```

The workflow is defined in:

```text
.github/workflows/ci.yml
```

## 3. GitHub Actions Workflow

The workflow uses GitHub Actions to automate the different stages.

### Workflow Triggers

The pipeline runs on:

- Push events to the `main` branch.
- Pull requests targeting the `main` branch.

This allows changes to be checked before they become part of the main branch.

### Jobs and Steps

A **Job** is a group of steps that run on a GitHub-hosted runner.

A **Step** is an individual action or command inside a job.

The workflow currently has two jobs:

- `security-scan`
- `build`

The build job depends on the security job:

```yaml
needs: [security-scan]
```

This means the build job will not start unless the security job succeeds.

## 4. Source Code Security

Before building the application, the pipeline performs two source-level security checks.

### 4.1 Gitleaks – Secret Scanning

Gitleaks scans the repository for exposed secrets such as:

- API keys
- Passwords
- Access tokens
- Other sensitive credentials

The checkout step uses:

```yaml
with:
  fetch-depth: 0
```

This downloads the full Git history instead of only the latest commit.

That matters because a secret might have been committed in an earlier revision and removed later.

Gitleaks helps detect accidental secret exposure before the application moves further through the pipeline.

### 4.2 Semgrep – SAST

Semgrep is used for Static Application Security Testing (SAST).

Unlike DAST, SAST analyzes source code without needing to run the application.

The workflow installs Semgrep using Python:

```yaml
- name: Setup Python for Semgrep
  uses: actions/setup-python@v6
  with:
    python-version: '3.x'

- name: Install Semgrep
  run: python -m pip install semgrep

- name: Semgrep SAST Scan
  run: semgrep scan --config p/java --error .
```

The selected ruleset is:

```text
p/java
```

It provides Java-focused security rules.

The `--error` option makes findings that Semgrep considers errors produce a non-zero exit status.

This makes Semgrep part of the pipeline's blocking checks.

## 5. Build and Test – Maven

After the source security checks pass, the pipeline builds and tests the application.

The command is:

```bash
./mvnw -B clean verify
```

What these options do:

- `clean`: removes previous build output.
- `verify`: runs the Maven lifecycle through verification, including compilation, tests and packaging.
- `-B`: enables batch mode, which is suitable for CI environments.

The project uses the Maven Wrapper (`mvnw`), so the runner does not need a separately installed Maven version.

### Test Results

During local verification, the following result was observed:

```text
Tests run: 84
Failures: 0
Errors: 0
Skipped: 0
BUILD SUCCESS
```

These are results from the local verification run, not a claim that every future CI run will produce the same result.

### Artifact Upload

After the Maven build, the generated JAR is uploaded as a GitHub Actions artifact:

```yaml
- name: Upload JAR Artifact
  uses: actions/upload-artifact@v7
  with:
    name: petclinic-jar
    path: target/*.jar
    if-no-files-found: error
```

This makes the build output available as a workflow artifact.

## 6. Dependency Vulnerability Remediation

During image scanning, Grype reported vulnerabilities in the Tomcat version included in the application dependencies.

The reported findings included High and Critical severity vulnerabilities.

After checking the dependency tree, the Tomcat version was overridden in `pom.xml`:

```xml
<properties>
    <java.version>17</java.version>
    <tomcat.version>11.0.30</tomcat.version>
</properties>
```

The resolved dependencies were checked using:

```bash
./mvnw dependency:tree
```

The Tomcat components were confirmed at version `11.0.30`.

This was a dependency-level remediation rather than simply ignoring the scanner findings.

The image scan must still be rerun in CI to verify the final result.

## 7. Docker Image Build

After Maven successfully packages the application, Docker builds the image.

The build command in GitHub Actions is:

```bash
docker build -t petclinic:${{ github.sha }} .
```

The Git commit SHA is used as the image tag.

This makes it easier to identify which source revision produced a particular image.

### Dockerfile

The Dockerfile uses a multi-stage structure:

```dockerfile
# Stage 1: Artifact
FROM scratch AS build

WORKDIR /build

COPY target/spring-petclinic-4.0.0-SNAPSHOT.jar app.jar

# Stage 2: Production
FROM eclipse-temurin:17-jre-alpine AS production

WORKDIR /app

RUN apk upgrade --no-cache \
    && apk del --no-cache gnupg

COPY --from=build /build/app.jar app.jar

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "app.jar"]
```

The first stage only holds the already-built JAR.

Maven compilation happens before Docker builds the image.

The production stage uses a Java 17 JRE Alpine image to run the application.

The image also removes the unused `gnupg` package after upgrading Alpine packages to reduce unnecessary packages in the final image.

This is a basic image-hardening measure, not a guarantee that the image contains no vulnerabilities.

## 8. DAST – OWASP ZAP Baseline

After building the image, the workflow starts the application in a Docker container:

```bash
docker run -d \
  --name petclinic-dast \
  -p 8080:8080 \
  petclinic:${{ github.sha }}
```

Before scanning, the workflow waits for the application to become available.

It checks the application endpoint using:

```bash
curl -fsS http://127.0.0.1:8080/
```

This avoids starting the scan before the application is ready.

### Why OWASP ZAP?

OWASP ZAP performs Dynamic Application Security Testing (DAST).

Unlike SAST, it tests the running application through HTTP requests.

The workflow uses the ZAP Baseline scan:

```yaml
- name: OWASP ZAP Baseline Scan
  uses: zaproxy/action-baseline@v0.15.0
  with:
    target: 'http://127.0.0.1:8080'
    fail_action: false
    allow_issue_writing: false
```

The Baseline scan focuses on passive scanning.

It examines HTTP responses and identifies potential security issues without performing the more aggressive active attacks used by a full scan.

### Important Configuration

```yaml
fail_action: false
```

This means ZAP alerts are not configured to fail the workflow.

The scan is currently used for visibility and reporting rather than as a blocking security gate.

A successful ZAP step does not mean the application has no vulnerabilities.

### Cleanup

After the scan, the temporary container is removed:

```yaml
- name: Cleanup DAST Container
  if: always()
  run: docker rm -f petclinic-dast || true
```

The `always()` condition makes cleanup run even when an earlier step fails.

## 9. Container Image Scanning – Grype

After the DAST stage, Grype scans the Docker image for known vulnerabilities.

The workflow uses:

```yaml
- name: Scan Image with Grype
  uses: anchore/scan-action@v7
  with:
    image: petclinic:${{ github.sha }}
    fail-build: true
    severity-cutoff: high
    cache-db: true
    output-format: table
```

Grype checks packages and dependencies in the image against its vulnerability database.

### Severity Threshold

The configured threshold is:

```yaml
severity-cutoff: high
```

This means High and Critical findings can fail the build.

Medium and Low findings do not cross this configured threshold.

This is a policy decision for this project. It does not mean that Medium and Low vulnerabilities are harmless.

### Why Grype?

Grype helps identify known vulnerabilities in operating system packages and application components included in the container image.

It complements the source-code checks but does not replace a dedicated dependency review or SCA process.

## 10. Publishing the Image to Docker Hub

Only after the previous steps succeed does the workflow publish the Docker image.

The login step uses GitHub repository secrets:

```text
DOCKERHUB_USERNAME
DOCKERHUB_TOKEN
```

The Docker Hub credentials are not stored directly in the workflow file.

### Push Condition

The login and push steps run only for push events:

```yaml
if: github.event_name == 'push'
```

This means pull requests can run the checks without publishing an image.

### Current Tag Strategy

The current workflow generates tags from `1` to `5` and reuses them in a cycle.

This was a simple way to test publishing, but it has a limitation: older tags can be overwritten.

A commit-SHA-based tag strategy is a better choice before implementing automated deployment.

## 11. Security Layers Covered

The project currently uses different tools for different security purposes.

| Security Area | Tool | Purpose |
|---|---|---|
| Secret Scanning | Gitleaks | Detect exposed credentials |
| SAST | Semgrep | Analyze source code |
| Build and Tests | Maven | Verify application build and tests |
| DAST | OWASP ZAP | Test the running application |
| Container Scanning | Grype | Detect known image vulnerabilities |

No single tool covers every security risk.

Using these checks together provides better coverage than relying on only one scanner.

## 12. Troubleshooting Notes

### PostgreSQL Connection Issues

During local integration testing, the application initially failed to authenticate with PostgreSQL.

The issue was caused by a local PostgreSQL service using port `5432`, which interfered with the intended Docker database connection.

The local service was stopped:

```bash
sudo systemctl stop postgresql
```

After resolving the port conflict, the integration tests completed successfully.

### Grype Reported Tomcat Vulnerabilities

Grype initially reported vulnerabilities in the Tomcat dependencies.

The dependency tree was inspected:

```bash
./mvnw dependency:tree
```

The Tomcat version was then updated through the Maven property:

```xml
<tomcat.version>11.0.30</tomcat.version>
```

The resolved dependency versions were checked again.

### GitHub Actions YAML Indentation

An indentation issue caused the workflow YAML to become invalid.

The Python setup and Semgrep steps were moved under the correct `steps` section.

YAML indentation is significant, so every step must be placed at the correct nesting level.

## 13. Current Limitations

The current implementation has some limitations:

- ZAP Baseline alerts do not currently block the pipeline.
- Grype blocks High and Critical findings, but lower-severity findings still need review.
- Docker tags are currently reused in a cycle.
- The pipeline publishes images but does not yet deploy them automatically.
- Monitoring has not yet been integrated.

These are planned improvements rather than completed features.

## 14. Next Steps

The next phase is to extend the pipeline beyond CI and image publishing.

Planned work:

1. Implement Continuous Deployment (CD) to OpenShift Developer Sandbox.
2. Deploy the image published to Docker Hub.
3. Configure an OpenShift Deployment, Service and Route.
4. Expose application metrics using Spring Boot Actuator and Micrometer.
5. Deploy and configure Prometheus.
6. Connect Grafana to Prometheus.
7. Build dashboards to monitor application health and performance.

The goal is to have a pipeline that not only builds and checks the application, but also deploys it and makes its runtime behavior observable.
