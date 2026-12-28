# Spring PetClinic: DevSecOps Pipeline & OpenShift Deployment

**Built by Abdelrahman Mohamed Anter**

A hands-on DevOps and DevSecOps project that builds a complete delivery workflow around the open-source Spring PetClinic application: build, test, secure, publish, deploy and monitor, using Docker, GitHub Actions, Red Hat OpenShift, PostgreSQL, Prometheus and Grafana.

> Spring PetClinic is an existing application maintained by the Spring team. My contribution is the DevOps/DevSecOps implementation: deployment infrastructure, automation, security integration and monitoring. This is a learning and portfolio project on the OpenShift Developer Sandbox, not a production deployment.

![Spring PetClinic deployed on OpenShift](docs/screenshots/oc-spring/petclinic-app.png)

---

## Implementation Results

| Area | Observed result |
|---|---|
| CI | Successful build, tests and security checks |
| CD | Successful application and monitoring deployment |
| Publishing | SHA-tagged image on Docker Hub |
| Application | 2/2 replicas running |
| PostgreSQL | Running with a Bound PVC |
| Prometheus | 2/2 application targets UP |
| Grype (local scan of `latest`) | 0 Critical, 0 High, 12 Medium |

Results observed at the time of testing, shown in the screenshots in this README.

---

## What I Designed and Implemented

- A multi-stage Dockerfile that packages the Maven-built JAR into a Java 17 JRE runtime image.
- GitHub Actions workflows for compilation, testing, security checks, image creation and publishing.
- Multiple security tools integrated into the delivery process.
- Commit-based image tagging, linking each deployed version to its source code.
- CI separated from CD, so an image can be redeployed without rebuilding.
- Automated deployment to OpenShift with the `oc` CLI.
- PostgreSQL deployed separately, with persistent storage.
- Configuration and credentials handled through Secrets and ConfigMaps.
- Prometheus pod discovery with namespace-scoped RBAC.
- Application metrics through Actuator and Micrometer.
- A provisioned Grafana data source, with a dashboard for application and JVM metrics.
- Investigation and resolution of pipeline, dependency and authentication issues.

## Architecture

```mermaid
flowchart TB
    Dev[Developer] --> Repo[GitHub Repository]
    Repo --> CI[CI: scan, test, build]
    CI --> Registry[(Docker Hub)]
    Dev --> CD[Manual CD workflow]
    CD --> OS
    Registry -->|image pull| App

    subgraph OS["OpenShift Developer Sandbox"]
        Route[Application Route] --> App[PetClinic x2]
        App --> DBService[PostgreSQL Service] --> DB[PostgreSQL Pod] --> PVC[(PVC)]
        Prom[Prometheus] -->|scrape| App
        Graf[Grafana] -->|query| Prom
    end
```

### Delivery Flow

1. Code is pushed to GitHub.
2. CI scans the source, builds and tests the application, then builds and scans the image.
3. A successful push run publishes the image to Docker Hub with the commit SHA.
4. The manual CD workflow receives the SHA to deploy.
5. It authenticates with OpenShift and deploys the application, database and monitoring stack.
6. Prometheus collects metrics from the application pods, and Grafana visualizes them.

---

## 1. Containerization with Docker

Maven builds the JAR first. The first Docker stage holds that artifact, and the second copies it into a Java 17 JRE Alpine runtime image, upgrading OS packages and removing GnuPG, which the application does not need. This keeps the build environment separate from the runtime: Maven and the source code are not part of the final image.

![Local Docker build](docs/screenshots/oc-spring/buildlocal.png)
*Verifying the image build locally, outside GitHub Actions.*

![Spring PetClinic running locally](docs/screenshots/oc-spring/springlocal.png)
*Testing the application locally before deploying to OpenShift.*

---

## 2. Continuous Integration

The CI workflow runs on pushes and pull requests targeting `main`.

```mermaid
flowchart TD
    A[Push or Pull Request] --> B[Gitleaks + Semgrep]
    B --> D[Maven Build and Tests]
    D --> E[Docker Build]
    E --> F[Start Application]
    F --> G[OWASP ZAP Baseline]
    G --> H[Cleanup Test Container]
    H --> I[Grype Image Scan]
    I --> J{Push to main?}
    J -->|Yes| K[Push SHA-tagged image]
    J -->|No| M[Checks only]
```

The build job starts only after the source code security job succeeds.

| Stage | Tool | Purpose | On failure |
|---|---|---|---|
| Secret detection | Gitleaks | Find exposed credentials | Blocks |
| SAST | Semgrep | Find insecure code patterns | Blocks |
| Build and tests | Maven | Compile and test | Blocks |
| Container build | Docker | Build the image | Blocks |
| DAST | OWASP ZAP Baseline | Passive scan of the running app | Alerts are report-only |
| Image scanning | Grype | Known vulnerabilities in the image | Blocks at High and above |
| Publishing | Docker Hub | Store the checked image | Push events only |

![CI build and scan stages](docs/screenshots/oc-spring/build-all-stages.png)
*Build, test, DAST, image scan and publish.*

![CI summary and artifacts](docs/screenshots/oc-spring/outcomes-of-ci.png)
*No leaks detected, with artifacts: application JAR, Gitleaks SARIF report and ZAP report.*

![Source code security stages](docs/screenshots/oc-spring/sourcecode-stages.png)
*Gitleaks and Semgrep run before the build.*

### Image Publishing

![Docker Hub image tag](docs/screenshots/oc-spring/dockerhub-image.png)

```text
docker.io/abdoomohamed/spring-petclinic:<commit-sha>
```

Each image can be traced to the exact commit it was built from.

---

## 3. Continuous Deployment

Deployment is a separate `workflow_dispatch` workflow. I didn't want every green build to deploy itself.

### Why separate CI and CD?

- A successful build does not automatically deploy.
- An existing image can be redeployed without rebuilding it.
- The operator controls which version is released.
- The SHA format is validated before deployment.

### Deployment steps

1. Accept the image SHA as input.
2. Install the OpenShift CLI and log in.
3. Verify cluster and namespace access.
4. Check required secrets and validate the SHA format.
5. Create or update the PostgreSQL Secret.
6. Apply PostgreSQL storage, Service and Deployment, and wait for rollout.
7. Apply the PetClinic Service, Deployment and Route.
8. Set the requested image and wait for rollout.
9. Create or update the Grafana admin Secret.
10. Apply Prometheus RBAC, configuration, Service and Deployment.
11. Apply the Grafana data source, Service, Deployment and Route.
12. Verify the final resources.

![CD deployment stages](docs/screenshots/oc-spring/cd-stages.png)
*An earlier deployment run, before monitoring was added.*

![CD deploying Prometheus and Grafana](docs/screenshots/oc-spring/prom&grafana-stages.png)
*The same controlled process now deploys the monitoring stack.*

![CI and CD history](docs/screenshots/oc-spring/cicd.png)
*The move to separate CI and CD, including failed runs I debugged.*

![All workflows](docs/screenshots/oc-spring/all-workflows.png)
*Workflow run history.*

---

## 4. Deployment on Red Hat OpenShift

Everything runs in the `abdoomo-dev` namespace.

| Resource | Name | Responsibility |
|---|---|---|
| Deployment | `petclinic-app-deployment` | Two application replicas |
| Service | `petclinic-app-svc` | Internal application access |
| Route | `petclinic-app-route` | External access |
| Deployment | `petclinic-postgres` | PostgreSQL |
| Service | `petclinic-postgres-service` | Internal database access |
| PVC | `petclinic-postgres-pvc` | Persistent database storage |
| Secret | `petclinic-postgres-secret` | Database configuration and credentials |

Monitoring adds Prometheus and Grafana Deployments, Services, ConfigMaps, a Grafana Route and Prometheus RBAC. The application reaches PostgreSQL through its Service, not a pod IP.

![OpenShift resources](docs/screenshots/oc-spring/oc-resources.png)
*Two application pods, one PostgreSQL pod, a Bound PVC and the application Route.*

![Routes](docs/screenshots/oc-spring/all-routes.png)
*Routes during testing.*

![Find Owners page](docs/screenshots/oc-spring/petclinic-app-users.png)
*Owner search on the deployed application, verifying database integration.*

### Persistent storage

PostgreSQL data lives on a PVC, so deleting or recreating the pod does not delete it. The PVC is a separate resource and needs care during cleanup.

---

## 5. DevSecOps and Security

The four tools cover different areas: exposed secrets, source code, the running application and container packages.

### Vulnerability remediation

The Grype gate (High and above) blocked the build on findings in both the Java dependencies and the Alpine packages. I fixed them instead of lowering the threshold or disabling the check.

| Component | Vulnerable version | Severity | CVEs recorded | What I did |
|---|---|---|---|---|
| Tomcat Embed Core | 11.0.27 | High / Critical | CVE-2026-106012 and others | Traced it in the Maven dependency tree as a transitive Spring Boot dependency, moved Spring Boot from 4.2.0 to 4.2.1 and set `tomcat.version` to 11.0.30 |
| BusyBox | 1.37.0-r31 | High | CVE-2026-38753, CVE-2026-38754, CVE-2026-38755 | Upgraded Alpine packages at build time (`apk upgrade --no-cache`) |
| OpenSSL | 3.5.9-r1 | High | CVE-2026-107493 | Upgraded Alpine packages at build time |

The runtime stage also removes GnuPG, which the application does not need.

The Coreutils 9.11-r0 findings are Medium, below the threshold, and are still open.

![Grype scan before the fix](docs/screenshots/oc-spring/critical-high.png)
*Before: High and Critical findings in Tomcat 11.0.27.*

*After the upgrade: only Medium findings remain.*

![Grype scan](docs/screenshots/oc-spring/grypelocal.png)

A documented local scan of the `latest` tag reported:

- 140 packages, 99 executables and 1,124 files cataloged.
- 0 Critical, 0 High and 12 Medium vulnerabilities.

This reflects that scan only. Images need regular rescanning.

### Secret management

Credentials come from GitHub Actions Secrets and Kubernetes Secrets. The workflows reference them and do not contain real passwords or tokens.

---

## 6. Monitoring with Prometheus and Grafana

```mermaid
flowchart LR
    App[PetClinic pods] -->|/actuator/prometheus| Prom[Prometheus]
    Graf[Grafana] -->|PromQL| Prom
    Graf --> Dash[Dashboard]
```

Actuator and the Micrometer Prometheus registry expose `/actuator/prometheus`. Only the required endpoints are exposed:

```properties
management.endpoints.web.exposure.include=health,info,prometheus
management.endpoint.health.show-details=never
```

Prometheus discovers pods in `abdoomo-dev` using a dedicated ServiceAccount, Role and RoleBinding. Relabeling keeps running pods labelled `app=petclinic` on port `8080`, so no pod IPs are configured by hand and replacement pods are discovered automatically.

![Prometheus targets](docs/screenshots/oc-spring/prom-targets.png)
*2/2 targets UP: both replicas were discovered and scraped.*

![Grafana dashboard](docs/screenshots/oc-spring/grafana-dash.png)
*Uptime, heap and non-heap memory, CPU, load average and open files.*

Prometheus and Grafana use `emptyDir`, so metrics and the manually imported dashboard do not survive pod replacement. Prometheus is internal in the committed manifests; a public Route I created for testing should not stay exposed without access control.

---

## 7. Engineering Challenges & Troubleshooting

| Challenge | Investigation | Solution |
|---|---|---|
| High and Critical image findings (Tomcat, BusyBox, OpenSSL) | Traced Tomcat through the Maven dependency tree; the others were Alpine packages | Updated Spring Boot, Tomcat and Alpine packages, and kept the Grype threshold |
| OpenShift login failed in GitHub Actions | Checked the inputs passed to the login action | Corrected the server URL input name |
| Workflow rejected as invalid | Located an indentation error in the Semgrep steps | Fixed the YAML structure |
| Exposing application metrics | Prometheus needs a metrics endpoint to scrape | Added Actuator and the Micrometer Prometheus registry |
| Finding pods without fixed addresses | Pod IPs change when pods are replaced | Pod discovery with namespace-scoped RBAC |
| Keeping database data across pods | Container storage is lost with the pod | Stored PostgreSQL data on a PVC |

---

## 8. Run Locally

Requires Git, Java 17 and Docker.

```bash
./mvnw -B clean verify
docker build -t petclinic:local .
docker run --rm -p 8080:8080 petclinic:local
```

Open <http://localhost:8080>. This uses the in-memory H2 database.

## 9. Deployment Configuration

| Secret | Purpose |
|---|---|
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub access token |
| `OPENSHIFT_SERVER` | OpenShift API endpoint |
| `OPENSHIFT_TOKEN` | OpenShift authentication token |
| `OPENSHIFT_NAMESPACE` | Deployment namespace (`abdoomo-dev`) |
| `POSTGRES_PASSWORD` | PostgreSQL password |
| `GRAFANA_ADMIN_PASSWORD` | Grafana admin password |

---

## 10. Detailed Documentation

| Document | Description |
|---|---|
| [Architecture](docs/architecture/architecture.md) | Components and relationships |
| [CI Pipeline](docs/ci-cd/ci-pipeline.md) | Stages, triggers and security gates |
| [CD Pipeline](docs/ci-cd/cd-pipeline.md) | Manual deployment process |
| [Security Scanning](docs/security/security-scanning.md) | Gitleaks, Semgrep, ZAP and Grype |
| [OpenShift Deployment](docs/openshift/deployment.md) | Application and database |
| [Networking](docs/openshift/networking.md) | Services and Routes |
| [Persistent Storage](docs/openshift/persistent-storage.md) | PostgreSQL PVC |
| [Monitoring Architecture](docs/monitoring/monitoring-architecture.md) | Metrics integration |
| [Prometheus](docs/monitoring/prometheus.md) | Scraping, discovery and RBAC |
| [Grafana](docs/monitoring/grafana.md) | Data source and dashboard |
| [Troubleshooting](docs/troubleshooting/troubleshooting.md) | Common issues |

## 11. What's Next

In the order I would do it:

1. **Health probes** for the application. A successful rollout only proves the container started, not that it can serve traffic.
2. **Alerting and secured monitoring**, so failures reach someone and metrics are not open to anyone.
3. **Durable monitoring:** persistent storage for Prometheus and Grafana, and the dashboard as code.
4. **GitOps and secrets:** Argo CD instead of `oc` from GitHub Actions, and Vault or External Secrets for rotation.
5. **Supply chain:** image signing, provenance, recurring rescans and automated rollback.
6. **Helm and Terraform.** Helm would stop the hardcoding of namespace and image tag. I haven't used Terraform in this project yet.

---

**Repository:** [spring-petclinic-oc](https://github.com/abd-elrahman-mohamed-anter/spring-petclinic-oc)  
**Container image:** [Docker Hub](https://hub.docker.com/r/abdoomohamed/spring-petclinic)
