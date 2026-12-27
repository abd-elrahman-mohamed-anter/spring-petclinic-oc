# Prometheus

Image `prom/prometheus:v3.2.1`, configured by the ConfigMap `prometheus-config`.

## Discovery

Job `spring-petclinic` uses `kubernetes_sd_configs` with `role: pod` in `abdoomo-dev`, and keeps only targets that are:

- in the `Running` phase,
- labelled `app=petclinic` (the database pod is `app=postgres`),
- on container port `8080`.

Pods are discovered individually, so each replica is scraped separately.

## RBAC

ServiceAccount `prometheus` is bound to Role `prometheus-discovery`, which allows only `get`, `list` and `watch` on pods in this namespace.

## Storage

Retention is 3 days, on `emptyDir`. All metric history is lost when the pod is replaced.

## Targets

![Targets](../screenshots/oc-spring/prom-targets.png)
*2/2 targets UP: the last scrape of both PetClinic pods succeeded at that moment. It is not a measure of availability over time.*

No alerting rules or Alertmanager are configured.
