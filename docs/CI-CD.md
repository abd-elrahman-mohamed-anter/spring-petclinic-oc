# CI/CD Pipeline & OpenShift Deployment

## 1. Overview

This project uses **GitHub Actions** to automate the Continuous Integration (CI) process and provide a separate, manually triggered Continuous Deployment (CD) workflow to deploy the application to **Red Hat OpenShift**.

The pipeline focuses on application quality, security scanning, container image creation, and controlled deployment.

The CI and CD processes are separated to avoid rebuilding and rescanning the application whenever a deployment is required.

## 2. CI/CD Architecture

The workflow consists of two independent GitHub Actions workflows:

- **CI:** Automatically builds, tests, scans, and publishes the Docker image.
- **CD:** Manually deploys a previously published Docker image to OpenShift using its Git SHA tag.

### Workflow

```text
Developer pushes code to GitHub
              |
              v
       GitHub Actions CI
              |
       +------+------+
       |             |
       v             v
 Security Scans   Maven Tests
       |             |
       +------+------+
              |
              v
        Docker Build
              |
              v
       OWASP ZAP DAST
              |
              v
        Grype Image Scan
              |
              v
       Docker Hub Push
              |
              v
     Image tagged with SHA
              |
              |
       Manual CD Trigger
              |
              v
       OpenShift Login
              |
              v
     Configure PostgreSQL
              |
              v
       Deploy PostgreSQL
              |
              v
      Deploy PetClinic
              |
              v
       Update Image SHA
              |
              v
       Verify Deployment
```

## 3. Continuous Integration (CI)

**Workflow file:** `.github/workflows/ci.yml`

### Triggers

The CI workflow runs automatically when:

- Code is pushed to the `main` branch.
- A Pull Request targets the `main` branch.

### Pipeline Stages

#### 3.1 Secret Scanning – Gitleaks

Gitleaks scans the repository for accidentally committed secrets, such as API keys, passwords, and tokens.

#### 3.2 Static Application Security Testing (SAST) – Semgrep

Semgrep analyzes the source code to identify potentially insecure coding patterns and common security issues.

#### 3.3 Application Build & Tests – Maven

Maven builds the Spring PetClinic application and executes the automated tests.

#### 3.4 Docker Image Build

The application is packaged into a Docker image.

The image is tagged using the Git commit SHA:

```text
petclinic:<GITHUB_SHA>
```

This provides traceability between the source code revision and the resulting container image.

#### 3.5 Dynamic Application Security Testing (DAST) – OWASP ZAP

OWASP ZAP Baseline performs a lightweight security scan against the running application.

The scan runs against:

```text
http://127.0.0.1:8080
```

The current configuration is report-only (`fail_action: false`), so findings are reported without automatically failing the workflow.

#### 3.6 Container Image Vulnerability Scanning – Grype

Grype scans the built Docker image for known vulnerabilities in operating system packages and application dependencies.

Current configuration:

- Severity cutoff: `high`
- Fail build: `true`

High-severity findings can therefore fail the CI workflow.

#### 3.7 Docker Hub Publishing

After the image passes the configured scanning steps, the workflow logs in to Docker Hub and publishes the image.

Repository:

```text
docker.io/abdoomohamed/spring-petclinic
```

Image naming convention:

```text
docker.io/abdoomohamed/spring-petclinic:<GITHUB_SHA>
```

Images are pushed only for `push` events, not Pull Requests.

## 4. Continuous Deployment (CD)

**Workflow file:** `.github/workflows/deploy.yml`

The deployment workflow uses GitHub Actions `workflow_dispatch`, allowing deployment to be triggered manually without running the build and security scanning stages again.

### Deployment Input

The workflow requires:

| Input | Description |
|---|---|
| `image_tag` | Full 40-character Git commit SHA of an image already published to Docker Hub |

Example:

```text
0e58414428b1f8e6d1dec701186a17e58e1738cb
```

The workflow validates the SHA format before proceeding.

### Deployment Steps

#### 4.1 Checkout Repository

Checks out the repository to access the Kubernetes and OpenShift manifests.

#### 4.2 Install OpenShift CLI

Installs the `oc` command-line tool on the GitHub Actions runner.

#### 4.3 OpenShift Authentication

Authenticates to the OpenShift cluster using GitHub repository secrets.

The workflow verifies the connection using:

```bash
oc whoami
oc project
```

#### 4.4 PostgreSQL Secret Configuration

Creates or updates the Kubernetes Secret:

```text
petclinic-postgres-secret
```

It contains:

- `POSTGRES_DB`
- `POSTGRES_USER`
- `POSTGRES_PASSWORD`

The database password is supplied through GitHub Actions Secrets and is not stored in the repository.

#### 4.5 PostgreSQL Deployment

Applies the PostgreSQL resources:

```bash
oc apply -f k8s/postgres/pvc.yaml
oc apply -f k8s/postgres/service.yaml
oc apply -f k8s/postgres/deployment.yaml
```

The workflow waits for PostgreSQL to become ready:

```bash
oc rollout status deployment/petclinic-postgres --timeout=5m
```

#### 4.6 PetClinic Deployment

Applies the application Service, Deployment, and OpenShift Route:

```bash
oc apply -f k8s/petclinic/service.yaml
oc apply -f k8s/petclinic/deployment.yaml
oc apply -f k8s/route.yaml
```

#### 4.7 Image Update

Updates the application Deployment to use the selected Docker Hub image:

```bash
oc set image deployment/petclinic-app-deployment \
  petclinic=docker.io/abdoomohamed/spring-petclinic:<IMAGE_SHA>
```

This ensures that the deployment uses the exact image selected during the manual CD run.

#### 4.8 Deployment Verification

The workflow waits for the application rollout:

```bash
oc rollout status deployment/petclinic-app-deployment --timeout=5m
```

It then displays the deployed resources:

```bash
oc get pods
oc get svc
oc get route petclinic-app-route
```

## 5. OpenShift Resources

The application is deployed in the OpenShift namespace:

```text
abdoomo-dev
```

The deployment consists of:

| Resource | Purpose |
|---|---|
| PetClinic Deployment | Runs the Spring Boot application |
| PetClinic Service | Exposes the application internally |
| OpenShift Route | Provides external HTTP access |
| PostgreSQL Deployment | Runs the PostgreSQL database |
| PostgreSQL Service | Provides internal database connectivity |
| PersistentVolumeClaim (PVC) | Provides persistent database storage |
| Kubernetes Secret | Stores PostgreSQL credentials |

### Application Replicas

The PetClinic Deployment is configured with two replicas.

PostgreSQL runs as a single replica.

### Persistent Storage

PostgreSQL uses a PersistentVolumeClaim named:

```text
petclinic-postgres-pvc
```

The database data is stored in persistent storage rather than relying only on the container filesystem.

## 6. GitHub Actions Secrets

The following repository secrets are required:

| Secret | Purpose |
|---|---|
| `OPENSHIFT_SERVER` | OpenShift API server URL |
| `OPENSHIFT_TOKEN` | OpenShift authentication token |
| `OPENSHIFT_NAMESPACE` | Target namespace |
| `POSTGRES_PASSWORD` | PostgreSQL database password |
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub access token |

Sensitive values must only be configured in GitHub Actions Secrets and must never be committed to the repository.

## 7. How to Run the Deployment

1. Push code to `main` or open a Pull Request to trigger CI.
2. Wait for the CI workflow to complete successfully.
3. Confirm that the Docker image was pushed to Docker Hub.
4. Open the GitHub repository.
5. Navigate to **Actions**.
6. Select **PetClinic CD - Manual Deploy**.
7. Click **Run workflow**.
8. Enter the full 40-character SHA of the published image.
9. Click **Run workflow** to start deployment.
10. Monitor the workflow until all deployment steps succeed.

**Important:** The selected image must already exist in Docker Hub. A successful CI run that publishes the image is required before deploying it.

## 8. Deployment Verification

After a successful deployment, the following commands can be used to inspect the OpenShift resources:

```bash
oc get pods
oc get deployments
oc get pvc
oc get svc
oc get route
```

Expected results:

- PostgreSQL Pod is Running and Ready.
- PetClinic Pods are Running and Ready.
- PostgreSQL PVC is Bound.
- Application and database Services exist.
- The OpenShift Route exposes the application.

The application should also be accessible through its OpenShift Route URL.

## 9. Screenshots

Screenshots documenting the CI/CD implementation and deployment results are stored in:

```text
docs/screenshots/
```

Recommended evidence:

| Screenshot | Description |
|---|---|
| `01-ci-pipeline.png` | Successful GitHub Actions CI run |
| `02-gitleaks-semgrep.png` | Secret scanning and SAST results |
| `03-zap-grype.png` | DAST and container image scanning |
| `04-dockerhub-image.png` | Published Docker image and SHA tag |
| `05-manual-cd.png` | Successful manual CD workflow |
| `06-openshift-topology.png` | OpenShift application topology |
| `07-openshift-pods.png` | Running application and database Pods |
| `08-pvc-storage.png` | PersistentVolumeClaim status |
| `09-services-route.png` | Services and OpenShift Route |
| `10-petclinic-app.png` | Running Spring PetClinic application |

## 10. Key Implementation Decisions

- CI and CD are separated to avoid unnecessary rebuilds during redeployment.
- Docker images use Git SHA tags instead of relying only on the mutable `latest` tag.
- Security scanning is integrated into the CI workflow.
- Docker images are published only after the configured scanning steps complete successfully.
- PostgreSQL credentials are managed through GitHub Actions Secrets and Kubernetes Secrets.
- PostgreSQL data is stored using persistent storage.
- Deployment is performed using the OpenShift CLI (`oc`) from GitHub Actions.
- The deployment workflow supports manually selecting a previously published image.

---

**Project Stack:** GitHub Actions, Maven, Docker, Docker Hub, Gitleaks, Semgrep, OWASP ZAP, Grype, Kubernetes, OpenShift, PostgreSQL, Spring Boot.
