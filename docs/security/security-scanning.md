# Security scanning

| Category | Tool | What it examines | Gate |
|---|---|---|---|
| Secret detection | Gitleaks | Commits, for credentials | Blocking |
| SAST | Semgrep `p/java` | Source code, without running it | Blocking (`--error`) |
| DAST | OWASP ZAP Baseline | The running app over HTTP, passive checks | Report-only |
| Container scanning | Grype | OS packages and Java libraries in the image | Blocking at High/Critical |

![CI summary](../screenshots/oc-spring/outcomes-of-ci.png)
*A run reporting no leaks, with Gitleaks, JAR and ZAP artifacts.*

## Grype results

The threshold is `high`: High and Critical findings fail the job; Medium and lower are reported only.

A documented **local** scan of `abdoomohamed/spring-petclinic:latest` showed 0 Critical, 0 High, **12 Medium**, all in `coreutils` packages with no fix listed. The image is not vulnerability-free. The current CI pushes SHA tags only, so this result does not necessarily describe a given SHA image.

![Local Grype scan](../screenshots/oc-spring/grypelocal.png)
*Local Grype scan: 12 Medium findings.*

## Remediation in the repository

`pom.xml` overrides `tomcat.version` to `11.0.30`, and the Dockerfile upgrades Alpine packages and removes `gnupg`.

## Limitations

- ZAP Baseline does not actively attack the application, and its alerts never fail the job.
- ZAP scans the H2 configuration, not the PostgreSQL deployment.
- No image signing or provenance verification.
- The CD token's permissions depend on the account that issued it.
