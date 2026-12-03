# Phaistos Helm chart

Deploys the `dideira/phaistos-web` image to Kubernetes (tested against k3s,
which ships with Traefik as its ingress controller).

The database is external (MariaDB), as with the previous `docker run`
deployment.

## What gets deployed

| Resource | Purpose |
|---|---|
| Deployment | nginx + gunicorn container (the existing image) |
| Service | ClusterIP on port 80 |
| Ingress | Traefik, hosts `phaistos.dide.ira.net` and `phaistos.dideira.gr` |
| Secret | `SECRET_KEY` and `DB_PASS` (unless `secret.existingSecret` is set) |
| Job (hook) | `manage.py migrate`, once per install/upgrade |

## Where to get the chart

On every published GitHub release the chart is pushed to GHCR
(`.github/workflows/helm_publish.yaml`) with the same version as the release /
Docker image tag:

```sh
helm show chart oci://ghcr.io/dideher/charts/phaistos --version 1.0.33
```

If the GHCR package is private, log in first (a GitHub token with
`read:packages`):

```sh
echo "$GITHUB_TOKEN" | helm registry login ghcr.io -u <github-user> --password-stdin
```

In the commands below, `./charts/phaistos` (a local checkout) can be replaced
by `oci://ghcr.io/dideher/charts/phaistos --version <version>`.

## Install

Keep secrets out of git. Either create the Secret yourself:

```sh
kubectl create namespace phaistos
kubectl -n phaistos create secret generic phaistos-secrets \
  --from-literal=SECRET_KEY='...' \
  --from-literal=DB_PASS='...'

helm upgrade --install phaistos ./charts/phaistos -n phaistos \
  --set secret.existingSecret=phaistos-secrets
```

or let the chart create it:

```sh
helm upgrade --install phaistos ./charts/phaistos -n phaistos --create-namespace \
  --set-string secret.secretKey='...' \
  --set-string secret.dbPassword='...'
```

To deploy a new release of the image:

```sh
helm upgrade phaistos ./charts/phaistos -n phaistos --reuse-values \
  --set image.tag=1.0.33
```

## Mapping from the old `docker run` script

| docker run | chart value |
|---|---|
| `DJANGO_SETTINGS_MODULE` | `django.settingsModule` |
| `SECRET_KEY`, `DB_PASS` | `secret.*` |
| `DB_NAME`, `DB_USER`, `DB_HOST`, `DB_PORT` | `database.*` |
| `VIRTUAL_HOST` (nginx-proxy) | `ingress.hosts` |
| `--add-host` | `hostAliases` |
| `--init` | `shareProcessNamespace: true` (always on) |
| image tag | `image.tag` (defaults to `appVersion`) |

## HTTPS

If TLS is terminated at Traefik, set:

```yaml
ingress:
  tls:
    - secretName: phaistos-tls
      hosts: [phaistos.dideira.gr]
django:
  secureProxySslHeader: true
```

`CSRF_TRUSTED_ORIGINS` defaults to `http://` and `https://` for every ingress
host, so logins and forms work over HTTPS without further settings. Set
`django.csrfTrustedOrigins` to replace that list.

## Image requirements

`RUN_MIGRATIONS`, `ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS` and
`SECURE_PROXY_SSL_HEADER` are honoured by images built from this branch
onwards. Older images (e.g. `1.0.32`) still work with the chart, but they also
run migrations on every pod start-up and ignore the host/CSRF settings.
