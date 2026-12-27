# OpenShift deployment

## Resources

| Kind | Name | Purpose |
|---|---|---|
| Deployment | `petclinic-app-deployment` | 2 app pods; requests 100m/256Mi, limits 500m/1Gi |
| Deployment | `petclinic-postgres` | 1 database pod; requests 100m/256Mi, limits 500m/512Mi |
| Deployment | `prometheus`, `grafana` | Monitoring |
| Service | `petclinic-app-svc`, `petclinic-postgres-service`, `prometheus`, `grafana` | Stable internal addresses |
| Route | `petclinic-app-route`, `grafana` | External access |
| Secret | `petclinic-postgres-secret`, `grafana-admin-secret` | Created by CD |
| ConfigMap | `prometheus-config`, `grafana-datasource` | Monitoring configuration |
| PVC | `petclinic-postgres-pvc` | Database data |
| ServiceAccount | `prometheus` | Identity for discovery |
| Role, RoleBinding | `prometheus-discovery` | Read pods in the namespace |

A Deployment keeps the requested number of Pods running; a Pod is one running instance and is replaceable.

PostgreSQL has startup, readiness and liveness probes using `pg_isready`. PetClinic has none.

![Cluster resources](../screenshots/oc-spring/oc-resources.png)
*Deployments, pods, the bound PVC and the application Route.*

## Manual deployment

CD is the normal path. To deploy by hand, from the repository root:

```bash
oc project abdoomo-dev

# read -s keeps the password out of shell history
read -rs POSTGRES_PASSWORD
oc create secret generic petclinic-postgres-secret \
  --from-literal=POSTGRES_DB=petclinic \
  --from-literal=POSTGRES_USER=petclinic \
  --from-literal=POSTGRES_PASSWORD="$POSTGRES_PASSWORD"

# PostgreSQL, PetClinic and the app Route (no Secrets, no monitoring)
oc apply -k k8s/

oc set image deployment/petclinic-app-deployment \
  petclinic=docker.io/abdoomohamed/spring-petclinic:<commit-sha>

read -rs GRAFANA_ADMIN_PASSWORD
oc create secret generic grafana-admin-secret \
  --from-literal=admin-password="$GRAFANA_ADMIN_PASSWORD"
oc apply -f k8s/monitoring/
```

## Useful commands

```bash
oc get deploy,pods,svc,route,pvc            # overall state
oc rollout status deployment/petclinic-app-deployment
oc logs deployment/petclinic-app-deployment # logs from one app pod
oc describe pod <pod>                       # events: image pull, scheduling, probes
oc get pods -l app=petclinic                # application pods
oc get pods -l app=postgres                 # database pod
```
