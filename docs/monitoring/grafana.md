# Grafana

Image `grafana/grafana:11.5.2`, user `admin`, password from `grafana-admin-secret`, sign-up disabled.

The ConfigMap `grafana-datasource` provisions a read-only default datasource pointing to `http://prometheus:9090` (proxy mode).

## Dashboard

![Dashboard](../screenshots/oc-spring/grafana-dash.png)
*"SpringBoot APM Dashboard" showing uptime, heap, CPU and load.*

The dashboard is **not** in the repository; only the datasource is provisioned. Grafana data is on `emptyDir`, so a replaced pod loses the dashboard and it must be imported again. Exporting its JSON and provisioning it would fix this.

The password variable applies when Grafana initialises its database. With `emptyDir`, that happens again on every new pod.
