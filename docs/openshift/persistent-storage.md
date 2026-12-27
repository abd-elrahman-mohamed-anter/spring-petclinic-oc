# Persistent storage

`petclinic-postgres-pvc` requests 512Mi, `ReadWriteOnce`, and is mounted at `/var/lib/postgresql`. The provisioned volume can be larger than requested (the sandbox screenshot shows 1Gi on `gp3`).

| Action | Effect on data |
|---|---|
| Delete the PostgreSQL pod | Kept. The Deployment creates a new pod that mounts the same PVC. |
| Delete the PVC | The claim is released and the data is normally lost, depending on the reclaim policy. |

```bash
oc get pvc petclinic-postgres-pvc
oc delete pod -l app=postgres   # safe for data; causes a short outage
```

`POSTGRES_PASSWORD` initialises an empty data directory only. Changing the Secret later does not change the password inside an existing database.

There is no backup job. A PVC is not a backup.
