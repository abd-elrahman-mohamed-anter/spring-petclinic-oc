# CD pipeline

File: [`.github/workflows/deploy.yml`](../../.github/workflows/deploy.yml)

CD is separate from CI and runs only through `workflow_dispatch`. The input `image_tag` selects an already published image, so you can redeploy without rebuilding or rescanning.

## Steps

1. Check out the repository and install `oc`.
2. Log in using `OPENSHIFT_SERVER`, `OPENSHIFT_TOKEN`, `OPENSHIFT_NAMESPACE`.
3. Verify access (`oc whoami`, `oc project`).
4. Check that both passwords are set, and that the tag is 40 lowercase hex characters. This checks the format, not that the image exists.
5. Create or update `petclinic-postgres-secret`.
6. Apply the PostgreSQL PVC, Service and Deployment; wait up to 5 minutes.
7. Apply the PetClinic Service, Deployment and Route.
8. `oc set image` to the requested SHA; wait for the rollout.
9. Create or update `grafana-admin-secret`.
10. Deploy Prometheus RBAC, config, Service and Deployment.
11. Deploy the Grafana datasource, Service, Deployment and Route.
12. List pods, services, routes and monitoring deployments.

Secrets are applied with `oc create ... --dry-run=client -o yaml | oc apply -f -`, which works on first and later runs.

![Deployment job](../screenshots/oc-spring/cd-stages.png)
*A run from before monitoring was added to the workflow.*

![Monitoring stages](../screenshots/oc-spring/prom%26grafana-stages.png)
*Deployment run including Prometheus and Grafana.*

## Behaviour to know

- `deployment.yaml` pins an older SHA. Each run applies that tag and then replaces it with yours, so the old image can start rolling out briefly. If the `set image` step fails, the old tag remains the desired state.
- There is no automatic rollback. To go back, run the workflow with an earlier SHA.
- A successful rollout only means the containers started; PetClinic has no readiness probe.
- Changing `prometheus-config.yaml` does not restart Prometheus. Run `oc rollout restart deployment/prometheus`.

## Workflow history

![CI and CD split](../screenshots/oc-spring/cicd.png)
*Run history around the move to separate CI and CD workflows, including failed runs.*

![All workflows](../screenshots/oc-spring/all-workflows.png)
*CI and CD runs listed separately.*

## Required GitHub Secrets

| Secret | Used by |
|---|---|
| `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN` | CI |
| `OPENSHIFT_SERVER`, `OPENSHIFT_TOKEN`, `OPENSHIFT_NAMESPACE` | CD |
| `POSTGRES_PASSWORD`, `GRAFANA_ADMIN_PASSWORD` | CD |

Set `OPENSHIFT_NAMESPACE` to `abdoomo-dev`, because the monitoring manifests hardcode it.
