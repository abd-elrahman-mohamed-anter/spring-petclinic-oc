# Troubleshooting

| Symptom | Check | Likely cause / fix |
|---|---|---|
| CI: Semgrep step fails | Job log | A finding was reported. Fix it or triage it. |
| CI: Grype step fails | Findings table | High/Critical finding. Update the dependency or base image. |
| CI: "Wait for PetClinic" times out | Printed container logs | The application failed to start. |
| Docker build cannot find the JAR | `ls target/` | Run `./mvnw -B clean verify` first. A version change in `pom.xml` also requires updating the Dockerfile. |
| CD: `Invalid image SHA` | Input value | Use the full 40-character lowercase SHA. |
| `ImagePullBackOff` | `oc describe pod <pod>` | The tag was never pushed (PR build or failed CI). |
| App cannot connect to database | `oc logs`, `oc get pods -l app=postgres` | Database not ready, or Secret password differs from the one stored in the PVC. |
| Prometheus shows no targets | `oc logs deployment/prometheus` | Check RBAC, pod label `app=petclinic`, and namespace. |
| Targets DOWN with 404 | Request `/actuator/prometheus` | The deployed image predates metrics support. Deploy a newer SHA. |
| Grafana dashboard disappeared | Pod age | `emptyDir` storage; import the dashboard again. |
