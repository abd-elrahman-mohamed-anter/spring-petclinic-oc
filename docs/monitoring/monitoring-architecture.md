# Monitoring architecture

```mermaid
flowchart LR
    A[Actuator + Micrometer] -->|exposes /actuator/prometheus| P[Prometheus]
    G[Grafana] -->|PromQL queries| P
    G --> D[Dashboard panels]
```

- **Scraping:** Prometheus pulls metrics from each app pod every 15s and stores them.
- **Querying:** Grafana reads that data from Prometheus. It never scrapes the app.
- **Visualising:** dashboard panels draw the query results.

The application includes `spring-boot-starter-actuator` and `micrometer-registry-prometheus`, with:

```properties
management.endpoints.web.exposure.include=health,info,prometheus
management.endpoint.health.show-details=never
```

A comment above these lines in `application.properties` says all endpoints are exposed; the actual value exposes three.

See [Prometheus](prometheus.md) and [Grafana](grafana.md).
