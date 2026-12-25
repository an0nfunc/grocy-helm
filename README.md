# Grocy Helm Chart

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A Helm chart for deploying [Grocy](https://grocy.info) — a self-hosted grocery and household management solution — on Kubernetes.

Uses the container image [`ghcr.io/itsh-cloud/grocy`](https://github.com/itsh-cloud/docker-grocy). It runs without root and with a read-only root filesystem. To upgrade from chart 0.x, see [From 0.x to 1.0](#from-0x-to-10).

## Prerequisites

- Kubernetes 1.26+
- Helm 3
- Gateway API CRDs installed (only if using `httpRoute`)

## Installing

### From OCI registry

```bash
helm install grocy oci://ghcr.io/an0nfunc/charts/grocy \
  --set env.TZ="Europe/Berlin" \
  --set ingress.enabled=true \
  --set ingress.className=nginx \
  --set 'ingress.hosts[0].host=grocy.example.com' \
  --set 'ingress.hosts[0].paths[0].path=/' \
  --set 'ingress.hosts[0].paths[0].pathType=Prefix'
```

Or with just the defaults (access via `kubectl port-forward`):

```bash
helm install grocy oci://ghcr.io/an0nfunc/charts/grocy
```

### From source

```bash
git clone https://github.com/an0nfunc/grocy-helm.git
cd grocy-helm
helm install grocy .
```

## Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `imagePullSecrets` | Image pull secrets | `[]` |
| `serviceAccount.create` | Create a ServiceAccount | `true` |
| `serviceAccount.name` | ServiceAccount name (auto-generated if empty) | `""` |
| `serviceAccount.annotations` | ServiceAccount annotations | `{}` |
| `serviceAccount.automountServiceAccountToken` | Automount API credentials | `false` |
| `image.repository` | Container image repository | `ghcr.io/itsh-cloud/grocy` |
| `image.tag` | Image tag (defaults to appVersion) | `""` |
| `image.pullPolicy` | Image pull policy | `IfNotPresent` |
| `env` | Map of environment variables | `{TZ: "Etc/UTC"}` |
| `extraEnv` | List-form env vars for valueFrom/secret refs | `[]` |
| `envFrom` | Bulk secret/configmap env mounting | `[]` |
| `podAnnotations` | Annotations added to pods only | `{}` |
| `podLabels` | Labels added to pods only | `{}` |
| `service.type` | Service type | `ClusterIP` |
| `service.port` | Service port | `80` |
| `persistence.enabled` | Enable persistent storage | `true` |
| `persistence.storageClass` | StorageClass (empty = cluster default) | `""` |
| `persistence.accessMode` | PVC access mode | `ReadWriteOnce` |
| `persistence.size` | PVC size | `1Gi` |
| `persistence.existingClaim` | Use an existing PVC | `""` |
| `persistence.subPath` | Folder of the volume that is mounted at `/data` | `data` |
| `extraVolumes` | Additional volumes | `[]` |
| `extraVolumeMounts` | Additional volume mounts | `[]` |
| `extraInitContainers` | Additional init containers | `[]` |
| `extraContainers` | Additional sidecar containers | `[]` |
| `ingress.enabled` | Enable Ingress | `false` |
| `ingress.className` | Ingress class name | `""` |
| `ingress.annotations` | Ingress annotations | `{}` |
| `ingress.hosts` | Ingress host rules | see values.yaml |
| `ingress.tls` | Ingress TLS config | `[]` |
| `httpRoute.enabled` | Enable Gateway API HTTPRoute | `false` |
| `httpRoute.annotations` | HTTPRoute annotations | `{}` |
| `httpRoute.parentRefs` | Gateway parent references | `[]` |
| `httpRoute.hostnames` | HTTPRoute hostnames | `[]` |
| `httpRoute.httpRedirect.enabled` | Enable HTTP-to-HTTPS redirect route | `false` |
| `httpRoute.httpRedirect.sectionName` | HTTP listener section name | `http` |
| `resources.requests.cpu` | CPU request | `50m` |
| `resources.requests.memory` | Memory request | `128Mi` |
| `resources.limits.memory` | Memory limit | `512Mi` |
| `livenessProbe` | Liveness probe configuration | HTTP GET `/login` |
| `readinessProbe` | Readiness probe configuration | HTTP GET `/login` |
| `startupProbe.enabled` | Enable startup probe (the container migrates the database before it opens its port) | `true` |
| `startupProbe.failureThreshold` | Startup probe failure threshold | `30` |
| `nodeSelector` | Node selector | `{}` |
| `tolerations` | Tolerations | `[]` |
| `affinity` | Affinity rules | `{}` |
| `topologySpreadConstraints` | Topology spread constraints | `[]` |
| `priorityClassName` | Pod priority class | `""` |
| `dnsConfig` | Pod DNS config | `{}` |
| `dnsPolicy` | Pod DNS policy | `""` |
| `podSecurityContext` | Pod security context | runs as `1000:1000`, see values.yaml |
| `securityContext` | Container security context | read-only root filesystem, no capabilities, see values.yaml |
| `commonLabels` | Labels added to all resources | `{}` |
| `commonAnnotations` | Annotations added to all resources | `{}` |

## Examples

See the [`examples/`](examples/) directory for complete values files:

### Minimal (port-forward)

```yaml
# Just use defaults — persistence enabled, no ingress
# Access via: kubectl port-forward svc/grocy 8080:80
```

### Traditional Ingress (nginx + cert-manager)

```yaml
ingress:
  enabled: true
  className: nginx
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
  hosts:
    - host: grocy.example.com
      paths:
        - path: /
          pathType: Prefix
  tls:
    - secretName: grocy-tls
      hosts:
        - grocy.example.com
```

### Gateway API HTTPRoute

```yaml
httpRoute:
  enabled: true
  hostnames:
    - grocy.example.com
  parentRefs:
    - name: default
      namespace: nginx-gateway
  httpRedirect:
    enabled: true
```

## Persistence

Grocy keeps its SQLite database, `config.php`, uploaded files and plugins in `/data`. The chart creates a PVC for it and mounts the folder `data` of that volume. Kubernetes creates the folder. Where it cannot give it to user `1000`, for example on some NFS servers, create it yourself with that owner.

To use an existing PVC:

```yaml
persistence:
  existingClaim: my-grocy-pvc
```

To disable persistence entirely (data lost on pod restart):

```yaml
persistence:
  enabled: false
```

**Backup**: Stop the pod and copy the contents of the volume, or use a tool such as Velero. Before a new Grocy version changes the database, the container saves it to `/data/backups`. Those copies hold only the database.

## Upgrading

The chart uses `strategy: Recreate` because SQLite cannot handle concurrent access from multiple pods. During upgrades the pod will be terminated before the new one starts, causing brief downtime.

A new Grocy version migrates the database when the pod starts.

### From 0.x to 1.0

Chart 1.0 replaces the deprecated image `lscr.io/linuxserver/grocy`. Your data stays on the same volume: chart 0.x mounted it at `/config` with Grocy's files in the folder `data`, and 1.0 mounts that folder at `/data`.

The commands use the release name `grocy`. With another release name, `kubectl get deployment` shows the name of the deployment. Add `-n <namespace>` if the release is in another namespace.

1. Back up the volume, see [Persistence](#persistence).
2. Write your current values to a file, unless you already keep them in one:

   ```bash
   helm get values grocy -o yaml > values.yaml
   ```

   If the file contains only `null`, you have no values of your own. Delete that line.

3. Change these values in the file:
   - **User**: remove `PUID` and `PGID` from `env`, the chart refuses them. If they were not `1000`, set `podSecurityContext.runAsUser`, `runAsGroup` and `fsGroup` to the old numbers.
   - **Image**: remove `image.repository` and `image.tag`.
   - **Login class**: add this if you come from Grocy 4.6 or older. Chart 0.1.0 installs Grocy 4.3.0.

     ```yaml
     env:
       GROCY_AUTH_CLASS: Grocy\Middleware\Auth\DefaultAuthMiddleware
     ```

     Grocy 4.7 renamed the login classes, and the pod does not start with the old name in `config.php`. The variable wins over the file. If you log in through a reverse proxy or LDAP, replace `DefaultAuthMiddleware` with `ReverseProxyAuthMiddleware` or `LdapAuthMiddleware`.
   - **Own mounts and containers**: the chart refuses `extraVolumeMounts` in `/config`. If your own volume was mounted at `/config`, use `mountPath: /data` with `subPath: data`, and keep `persistence.enabled` at `false`. Change paths below `/config/data` to `/data`. Remove mounts for other files in `/config`, such as the nginx and PHP settings, because the new image does not read them. The pod's volume is now called `data`, before it was `config`. The names `data` and `tmp` are taken, so do not use them in `extraVolumes`.
   - **Port**: the container listens on 8080, before it was 80. Change this in your own network policies and sidecars. The Service keeps its port.
   - **Sidecars and init containers**: they now run as `1000:1000` too, unless they set their own `securityContext`. If one of them calls the Kubernetes API, set `serviceAccount.automountServiceAccountToken` to `true`.
4. Upgrade with the file:

   ```bash
   helm upgrade grocy oci://ghcr.io/an0nfunc/charts/grocy --version 1.0.0 -f values.yaml
   ```

   Do not use `--reuse-values`. It keeps the defaults of the old chart, including `PUID` and the old image.

On the first start the container saves the old database to `/data/backups/grocy-unknown.db` and then migrates it. If the pod does not start, `kubectl logs deployment/grocy` shows the reason. The pod has 5 minutes for the migration. For a very large database, raise `startupProbe.failureThreshold`.

To go back, you need the backup of the volume, because an older Grocy does not work with a database that a newer one has migrated:

1. Run `helm rollback grocy`.
2. Stop the pod with `kubectl scale deployment grocy --replicas=0`.
3. Restore the backup of the volume.
4. Start the pod with `kubectl scale deployment grocy --replicas=1`.

## Uninstalling

```bash
helm uninstall grocy
```

**Note**: The PVC with your data stays. To delete it:

```bash
kubectl delete pvc grocy
```
