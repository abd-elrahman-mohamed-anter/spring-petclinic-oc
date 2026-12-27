# Networking

| Service | Port | Public Route in repository |
|---|---|---|
| `petclinic-app-svc` | 8080 | `petclinic-app-route` (HTTP, no TLS configured) |
| `petclinic-postgres-service` | 5432 | None |
| `prometheus` | 9090 | None |
| `grafana` | 3000 | `grafana` (edge TLS, HTTP redirected) |

All Services are ClusterIP, reachable inside the cluster. A Route publishes a Service outside it.

The app Route serves plain HTTP. Its Actuator endpoints (`health`, `info`, `prometheus`) are reachable through it too.

## Manually created Prometheus Route

The screenshot shows a Prometheus Route created with `oc create route edge`. It is not in the manifests, and Prometheus has no authentication configured here, so anyone with the URL can read the metrics. Prefer `oc port-forward`, and remove the Route with:

```bash
oc delete route prometheus
```

![Routes](../screenshots/oc-spring/all-routes.png)
*Routes at the time of testing, including the manual Prometheus one.*
