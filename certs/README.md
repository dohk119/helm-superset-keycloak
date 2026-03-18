# TLS Certificates

Self-signed certificates for Keycloak and Superset ingress.

## Keycloak certificate

```bash
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout keycloak.key \
  -out keycloak.crt \
  -subj "/CN=keycloak.$(minikube ip).nip.io"
```

### Option A — inject via values.yaml (managed by Helm)

```bash
# Base64-encode and paste into values.yaml under keycloak.tls.crt / keycloak.tls.key
base64 -w0 keycloak.crt
base64 -w0 keycloak.key
```

### Option B — create the secret manually (same as before)

```bash
kubectl create secret tls keycloak-tls-secret \
  --cert=keycloak.crt --key=keycloak.key -n trino
```

---

## Superset certificate

```bash
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout superset.key \
  -out superset.crt \
  -subj "/CN=superset.$(minikube ip).nip.io"
```

### Option A — inject via values.yaml (managed by Helm)

```bash
base64 -w0 superset.crt
base64 -w0 superset.key
# Paste into values.yaml under supersetTls.crt / supersetTls.key
```

### Option B — create the secret manually

```bash
kubectl create secret tls superset-tls-secret \
  --cert=superset.crt --key=superset.key -n trino
```
