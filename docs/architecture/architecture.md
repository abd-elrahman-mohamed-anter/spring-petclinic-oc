# Architecture

## Components

| Component | Replicas | Exposure | Storage |
|---|---|---|---|
| PetClinic | 2 | Route `petclinic-app-route` | None |
| PostgreSQL | 1 | ClusterIP only | PVC `petclinic-postgres-pvc` |
| Prometheus | 1 | ClusterIP only (in the manifests) | `emptyDir` |
| Grafana | 1 | Route `grafana` | `emptyDir` |

## Request and metrics flow

```mermaid
flowchart TB
    User -->|Route| AppSvc[petclinic-app-svc:8080]
    AppSvc --> P1[PetClinic pod]
    AppSvc --> P2[PetClinic pod]
    P1 --> DbSvc[petclinic-postgres-service:5432]
    P2 --> DbSvc
    DbSvc --> DB[PostgreSQL pod] --> PVC[(PVC)]
    Prom[Prometheus] -->|/actuator/prometheus| P1
    Prom -->|/actuator/prometheus| P2
    Grafana -->|prometheus:9090| Prom
```

The application selects its database with `SPRING_PROFILES_ACTIVE=postgres` and reads the connection from `POSTGRES_URL`, `POSTGRES_USER` and `POSTGRES_PASS`. Credentials come from the Secret `petclinic-postgres-secret`.

Two application replicas do not make the system highly available: there is one database pod, and the app has no health probes.
