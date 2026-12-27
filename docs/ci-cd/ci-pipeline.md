# CI pipeline

File: [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml)

**Triggers:** pushes to `main` and pull requests targeting `main`.

```mermaid
flowchart TB
    A[security-scan: Gitleaks, Semgrep] -->|needs| B[Maven verify]
    B --> C[Upload JAR] --> D[Docker build] --> E[Run container]
    E --> F[ZAP Baseline] --> G[Remove container] --> H[Grype]
    H --> I{push event?}
    I -->|yes| J[Login and push SHA tag]
    I -->|no| K[End]
```

## Job 1: `security-scan`

Checks out the full history (`fetch-depth: 0`) so Gitleaks can see past commits, then installs Semgrep and runs:

```bash
semgrep scan --config p/java --error .
```

`--error` makes any finding fail the job.

![Source code security job](../screenshots/oc-spring/sourcecode-stages.png)
*The secret scanning and SAST job.*

## Job 2: `build`

Runs only if job 1 succeeds (`needs`).

1. Set up Temurin Java 17 with Maven caching.
2. `./mvnw -B clean verify` compiles, tests and packages.
3. Upload `target/*.jar` as `petclinic-jar`; fails if no file is found.
4. `docker build -t petclinic:<sha> .`
5. Start `petclinic-dast` on port 8080. No profile is set, so it uses H2.
6. Poll `/` up to 30 times, 5 seconds apart. On timeout, print logs and fail.
7. Run ZAP Baseline (`fail_action: false`).
8. Remove the container (`if: always()`).
9. Scan the image with Grype (`severity-cutoff: high`).
10. On push events, log in to Docker Hub, tag with the commit SHA and push.

![Build job stages](../screenshots/oc-spring/build-all-stages.png)
*A successful build, scan and publish run.*

## Dockerfile

The first stage (`FROM scratch`) only holds the JAR that Maven already built; nothing is compiled inside Docker. The runtime stage is `eclipse-temurin:17-jre-alpine`, runs `apk upgrade`, removes `gnupg` and starts the JAR. The Dockerfile sets no `USER`.

![Local image build](../screenshots/oc-spring/buildlocal.png)
*Local build of the two-stage image.*

## Image tags

The SHA tag links an image to the commit it was built from, and the pushed image is the one Grype scanned on the runner.

![Docker Hub tag](../screenshots/oc-spring/dockerhub-image.png)
*A SHA-tagged image on Docker Hub.*

## What stops publication

A failure in Gitleaks, Semgrep, Maven, the Docker build, the readiness wait or Grype. ZAP alerts do not.
