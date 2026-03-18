# helm-superset-trino-keycloak

> **⚠ WARNING: Proof of concept — Not suitable for production**
>
> This chart is a proof of concept created for evaluation and learning purposes. It has not been security-audited, has no official support, and may contain insecure or incomplete configurations. **Use in production environments is strongly discouraged.**

Composite Helm chart that deploys the full data analytics stack in a single release:

| Component | Source |
|-----------|--------|
| **Trino** | Chart dependency — `trinodb.github.io/charts` 1.41.0 |
| **Apache Superset** | Chart dependency — `apache.github.io/superset` 0.15.2 |
| **PostgreSQL** | Custom template (backend for Superset) |
| **Redis** | Custom template (backend for Superset) |
| **Keycloak Ingress** | Custom template (Keycloak app deployed separately) |

## Prerequisites

```bash
minikube addons enable ingress
kubectl create namespace trino

# Add Helm repos
helm repo add trinodb https://trinodb.github.io/charts/
helm repo add superset https://apache.github.io/superset
helm repo update
```

## Deploy Keycloak (external — required before this chart)

Keycloak is not included as a chart dependency. Deploy it separately:

```bash
# Deploy Keycloak from official quickstart
kubectl create -f https://raw.githubusercontent.com/keycloak/keycloak-quickstarts/latest/kubernetes/keycloak.yaml -n trino

# Import realm configuration via the Keycloak admin UI
# Realm export is at: ../keycloak/realm-export.json
```

## TLS certificates

Generate self-signed certs before deploying (see `certs/README.md`):

```bash
# Keycloak cert
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout certs/keycloak.key -out certs/keycloak.crt \
  -subj "/CN=keycloak.$(minikube ip).nip.io"

# Superset cert
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout certs/superset.key -out certs/superset.crt \
  -subj "/CN=superset.$(minikube ip).nip.io"
```

Then either:

**Option A** — let Helm manage the secrets (recommended):

```bash
# Encode certs and inject into values
KEYCLOAK_CRT=$(base64 -w0 certs/keycloak.crt)
KEYCLOAK_KEY=$(base64 -w0 certs/keycloak.key)
SUPERSET_CRT=$(base64 -w0 certs/superset.crt)
SUPERSET_KEY=$(base64 -w0 certs/superset.key)

helm upgrade --install stk . -n trino \
  --set keycloak.tls.crt="$KEYCLOAK_CRT" \
  --set keycloak.tls.key="$KEYCLOAK_KEY" \
  --set supersetTls.crt="$SUPERSET_CRT" \
  --set supersetTls.key="$SUPERSET_KEY"
```

**Option B** — create secrets manually (then deploy without TLS values):

```bash
kubectl create secret tls keycloak-tls-secret \
  --cert=certs/keycloak.crt --key=certs/keycloak.key -n trino

kubectl create secret tls superset-tls-secret \
  --cert=certs/superset.crt --key=certs/superset.key -n trino
```

## Install

```bash
# Pull chart dependencies
helm dependency update

# Deploy (release name "stk" → PostgreSQL service will be "infra-postgres")
helm upgrade --install stk . -f values.yaml --namespace trino --create-namespace
```

## Upgrade

```bash
helm upgrade stk . -f values.yaml -n trino
```

## Validate before deploying

```bash
helm lint .
helm template . -f values.yaml
```

## Key configuration points in values.yaml

| Section | Purpose |
|---------|---------|
| `trino` | Trino workers, JVM heap, ingress host |
| `infra.postgres` | PostgreSQL image, credentials, storage |
| `infra.redis` | Redis image, auth password |
| `keycloak.ingress` | Keycloak host, TLS secret name |
| `keycloak.tls` | Base64 cert/key for Keycloak ingress |
| `supersetTls` | Base64 cert/key for Superset ingress |
| `superset.configOverrides.enable_oauth` | Keycloak OAuth2 client config (Python) |
| `superset.supersetNode.connections` | DB/Redis hosts — must match `infra.*.serviceName` |

## Troubleshooting

### Superset

### Init-db job fails with `ModuleNotFoundError: No module named 'psycopg2'`

Already handled in this chart: the `bootstrapScript` in `values.yaml` installs `psycopg2-binary`, `trino`, `authlib` and `mysqlclient` before Superset starts. See [upstream discussion](https://github.com/apache/superset/discussions/31431).

### SSL error when connecting Superset to Trino (`CERTIFICATE_VERIFY_FAILED`)

Trino PASSWORD authentication requires HTTPS, but Superset rejects self-signed certificates:

```
SSLError: certificate verify failed: self-signed certificate
```

**Solution:** when adding Trino as a database in the Superset UI, go to
`Advanced → Other → Engine Parameters` and add:

```json
{"connect_args": {"verify": false}}
```

If basic authentication (username/password) is also required:

```json
{
    "auth_method": "basic",
    "auth_params": {
        "username": "<username>",
        "password": "<password>"
    }
}
```

### Trino

Trino seems to not accept PASSWORD authentication if SSL is not enable. To solve this a kestore is mandatory and need to be configured.

Generate keystore.

```bash
keytool -genkeypair \
  -alias trino \
  -keyalg RSA \
  -keysize 2048 \
  -keystore keystore.jks \
  -storepass mi_password_fuerte \
  -keypass mi_password_fuerte \
  -validity 3650 \
  -dname "CN=trino, OU=IT, O=Empresa, L=Madrid, C=ES" \
  -ext "SAN=dns:trino,dns:trino.trino,dns:trino.trino.svc,dns:trino.trino.svc.cluster.local,dns:localhost,ip:127.0.0.1"
```

Generate the secret

```bash
kubectl create secret generic trino-keystore --from-file=keystore.jks=keystore.jks -n trino
```

In values.yaml inside server add

```yaml
  config:
    path: /etc/trino
    https:
      enabled: true
      port: 8443
      keystore:
        path: /etc/trino/keystore/keystore.jks

coordinator:
  additionalVolumes:
    - name: keystore-volume
      secret:
        secretName: trino-keystore        
```

For some reason I haven't found a place to put keystorage key in values yaml. As a temporal fix, add this lines in *configmap-coordinator.yaml*

```yaml
  config.properties: |
    coordinator=true
    ...
    http-server.https.keystore.key=mi_password_fuerte
    http-server.authentication.allow-insecure-over-http=true
    internal-communication.shared-secret=trino-password-authentication
```

---

## Architecture

```
User → NGINX Ingress
         ├── superset.*.nip.io  → Superset (port 8088)
         ├── keycloak.*.nip.io  → Keycloak  (port 8080, external)
         └── trino.*.nip.io     → Trino Coordinator (port 8080)

Superset → PostgreSQL (infra-postgres:5432)
         → Redis      (infra-redis:6379)
         → Trino      (via SQL Alchemy trino connector)

Auth: Keycloak ←→ Superset (OAuth2)
      Keycloak ←→ Trino    (optional JWT/OAuth2)
```
