# phaistos

- [Development](#development)
- [Deployment](#deployment)
  - [Option 1: Docker](#option-1-docker)
  - [Option 2: Kubernetes (k3s) with Helm](#option-2-kubernetes-k3s-with-helm)

## Development

The project is using [uv](https://docs.astral.sh/uv) as package and project 
manager. So, to get started working you first need to [install uv](https://docs.astral.sh/uv/getting-started/installation/)
and then issue the following command : 

```commandline
uv sync --extra dev
```

or if you still need `pip` compatible env : 

```commandline
uv pip install -r pyproject.toml --extra dev 
```

### Dependencies

Make sure you have a running MySQL database. If not you could 
spawn one with docker like :

Create a docker volume :
```commandline
docker volume create mysql-data
```

Create a MySQL instance
```commandline
docker run \
    -e MYSQL_ROOT_USERNAME=root \
    -e MYSQL_ROOT_PASSWORD=root_password \
    -v mysql-data:/var/lib/mysql \
    --name mysql \
    --restart unless-stopped \
    -d \
    mysql:8.0
```

Once the database instance is up & running, connect as a `root`
user and create a database :

```sql
mysql> create database phaistos_db character set utf8;
```

and finally, create the db user

```sql
CREATE USER 'phaistos'@'%' IDENTIFIED WITH mysql_native_password BY 'phaistos';
GRANT ALL PRIVILEGES ON phaistos_db.* TO 'phaistos'@'%';
flush privileges;
```

## Deployment

### Option 1: Docker

Create a Docker network for the app
```commandline
docker network create phaistos-net
```

Attach the running mysql container to the application's network (assume the mysql container is called `mysql`)

```commandline
docker network connect --alias mysql phaistos-net mysql
```
```commandline
docker build . -t dideira/phaistos-web:latest
```

```commandline
docker run --rm -it --name phaistos \
    -e DJANGO_SETTINGS_MODULE=phaistos.settings.staging \
    -e DB_NAME=phaistos_db \
    -e DB_USER=phaistos \
    -e DB_PASS=phaistos \
    -e DB_HOST=mysql \
    -e DB_PORT=3306 \
    -e VIRTUAL_HOST=phaistos-dev.dide.ira.net \
    --network phaistos-net \
    dideira/phaistos-web:latest
```

or for local development

```commandline
docker run --rm -it --name phaistos \
    -e DJANGO_SETTINGS_MODULE=phaistos.settings.docker-dev \
    -p 8000:80 \
    dideira/phaistos-web:latest
```

or daemonize it
```commandline
docker run --name phaistos \
    -e DJANGO_SETTINGS_MODULE=phaistos.settings.staging \
    -e DB_NAME=phaistos_db \
    -e DB_USER=phaistos \
    -e DB_PASS=phaistos \
    -e DB_HOST=mysql \
    -e DB_PORT=3306 \
    -e VIRTUAL_HOST=phaistos-dev.dide.ira.net \
    -d \
    --network phaistos-net \
    --restart unless-stopped \
    dideira/phaistos-web:latest
```

#### Nginx Proxy

In case you need a nginx proxy, then you may

```commandline
docker network create nginx-proxy
```

```commandline
docker run -d -p 80:80 --restart unless-stopped \
    --name nginx-proxy \
    -v /var/run/docker.sock:/tmp/docker.sock:ro \
    --net nginx-proxy \
    jwilder/nginx-proxy
```

Don't forget to add the nginx-proxy container to the `phaistos-net` network
```commandline
docker network connect phaistos-net nginx-proxy
```

### Option 2: Kubernetes (k3s) with Helm

The Helm chart lives in [`charts/phaistos`](charts/phaistos) (see its
[README](charts/phaistos/README.md) for every configurable value). It deploys
the same `dideira/phaistos-web` image, a Service, a Traefik Ingress (the k3s
default) for `phaistos.dide.ira.net` / `phaistos.dideira.gr`, and a Job that
runs the database migrations before every install/upgrade. The database stays
external (MariaDB).

#### How the chart is published

When a GitHub release is published (e.g. tag `v1.0.33`):

1. `build_push_docker.yaml` pushes the image `dideira/phaistos-web:1.0.33`
2. `helm_publish.yaml` pushes the chart to
   `oci://ghcr.io/dideher/charts/phaistos` with version **`1.0.33`**, whose
   default image tag is also `1.0.33`

So the chart version you install is the application version you get.

#### Prerequisites

- `kubectl` pointing at the k3s cluster. On the k3s host itself:
  `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml`; from another machine, copy
  that file and replace `127.0.0.1` with the server's address.
- [Helm](https://helm.sh/docs/intro/install/) 3.8 or newer (OCI registry
  support).
- The database (`mysql.internal.dide.ira.net`) reachable from the cluster
  nodes, and DNS for the hostnames pointing at the k3s node.
- If the GHCR package is private, log in once with a GitHub token that has
  `read:packages`:

  ```commandline
  echo "$GITHUB_TOKEN" | helm registry login ghcr.io -u <github-user> --password-stdin
  ```

Check that a chart version is available:

```commandline
helm show chart oci://ghcr.io/dideher/charts/phaistos --version 1.0.33
```

#### First deployment

1. Create the namespace:

   ```commandline
   kubectl create namespace phaistos
   ```

2. Create the Secret holding the Django secret key and the database password
   (keys must be `SECRET_KEY` and `DB_PASS`). Don't commit these values
   anywhere:

   ```commandline
   kubectl -n phaistos create secret generic phaistos-secrets \
       --from-literal=SECRET_KEY='<django-secret-key>' \
       --from-literal=DB_PASS='<database-password>'
   ```

   To generate a new secret key:

   ```commandline
   python3 -c "import secrets; print(secrets.token_urlsafe(50))"
   ```

3. Decide on the settings for this installation. Only what differs from the
   [defaults](charts/phaistos/values.yaml) needs to be given. Either put them
   in a values file (option A) or pass them on the command line (option B).

   **Option A: values file.** Write e.g. `phaistos-values.yaml` (keep it next
   to your kubeconfig, not in this repository):

   ```yaml
   secret:
     existingSecret: phaistos-secrets

   database:
     host: mysql.internal.dide.ira.net
     port: 3306
     name: phaistos_db
     user: phaistos

   ingress:
     hosts:
       - phaistos.dide.ira.net
       - phaistos.dideira.gr

   # Same as `docker run --add-host`, only if still needed
   # hostAliases:
   #   - ip: "192.168.2.196"
   #     hostnames: [phaistos.dide.ira.net]

   # resources:
   #   requests: {cpu: 100m, memory: 384Mi}
   #   limits: {memory: 768Mi}
   ```

   **Option B: inline overrides.** The same settings as `--set` flags, to be
   added to the `helm install` command in the next step instead of
   `-f phaistos-values.yaml`:

   ```commandline
   --set secret.existingSecret=phaistos-secrets \
   --set database.host=mysql.internal.dide.ira.net \
   --set database.port=3306 \
   --set database.name=phaistos_db \
   --set database.user=phaistos \
   --set 'ingress.hosts={phaistos.dide.ira.net,phaistos.dideira.gr}' \
   ```

   and, only if needed:

   ```commandline
   --set 'hostAliases[0].ip=192.168.2.196' \
   --set 'hostAliases[0].hostnames={phaistos.dide.ira.net}' \
   --set resources.requests.cpu=100m \
   --set resources.requests.memory=384Mi \
   --set resources.limits.memory=768Mi \
   ```

   Lists are written as `{a,b}` and list items as `name[0].field`; keep the
   single quotes so the shell leaves the braces alone. Both options can be
   combined: `--set` wins over `-f`.

4. Install, with the values file (option A):

   ```commandline
   helm install phaistos oci://ghcr.io/dideher/charts/phaistos \
       --version 1.0.33 \
       -n phaistos \
       -f phaistos-values.yaml \
       --wait --timeout 10m
   ```

   or with inline overrides (option B):

   ```commandline
   helm install phaistos oci://ghcr.io/dideher/charts/phaistos \
       --version 1.0.33 \
       -n phaistos \
       --set secret.existingSecret=phaistos-secrets \
       --set database.host=mysql.internal.dide.ira.net \
       --set 'ingress.hosts={phaistos.dide.ira.net,phaistos.dideira.gr}' \
       --wait --timeout 10m
   ```

   To see the manifests Helm would apply without installing anything, run
   the same command as `helm template` (drop `--wait --timeout 10m`) or add
   `--dry-run`.

   `--wait` returns once the migration Job has finished and the pod is ready.

5. Check it:

   ```commandline
   kubectl -n phaistos get pods,svc,ingress
   kubectl -n phaistos logs deploy/phaistos -f
   ```

   If a migration fails, the install stops and the Job's logs show why:
   `kubectl -n phaistos logs job/phaistos-migrate`.

If you are moving from the Docker deployment, stop the old `phaistos`
container once the Helm release is up and DNS points at the k3s node.

#### Upgrading to a new release

After a new GitHub release (e.g. `v1.0.34`) has been published and both
workflows have finished:

```commandline
helm upgrade phaistos oci://ghcr.io/dideher/charts/phaistos \
    --version 1.0.34 \
    -n phaistos \
    -f phaistos-values.yaml \
    --wait --timeout 10m
```

If you installed with inline overrides (option B), either repeat the same
`--set` flags, or keep the values you set on the previous release with
`--reset-then-reuse-values` (Helm 3.14+):

```commandline
helm upgrade phaistos oci://ghcr.io/dideher/charts/phaistos \
    --version 1.0.34 \
    -n phaistos \
    --reset-then-reuse-values \
    --wait --timeout 10m
```

This keeps your own overrides and takes every other value from the new
chart's defaults. (The older `--reuse-values` also keeps the *previous chart's*
defaults, so values added in a newer chart would be missing.)
`helm -n phaistos get values phaistos` shows the overrides currently in use.

Migrations run first, then the pods are replaced one by one. Follow it with:

```commandline
kubectl -n phaistos rollout status deploy/phaistos
```

The same command (with the current version) applies changes made to
`phaistos-values.yaml`. To change a secret, recreate it and restart the pods:

```commandline
kubectl -n phaistos create secret generic phaistos-secrets \
    --from-literal=SECRET_KEY='...' --from-literal=DB_PASS='...' \
    --dry-run=client -o yaml | kubectl apply -f -
kubectl -n phaistos rollout restart deploy/phaistos
```

#### Other useful commands

```commandline
helm -n phaistos list                     # installed version
helm -n phaistos history phaistos         # previous revisions
helm -n phaistos rollback phaistos <rev>  # go back to a revision
helm -n phaistos uninstall phaistos       # remove (the Secret you created stays)
```

Rolling back does not undo database migrations.

#### Development builds of the chart

While the `feature/helm-chart` branch is open, every push to it also publishes
the image `dideira/phaistos-web:sha-<commit>` and a chart with version
`0.1.0-dev.<run number>` that uses that image. Find the version in the
"Helm Chart Publish" run on GitHub Actions, then install it as above with
`--version 0.1.0-dev.<run number>` (Helm needs the exact version for
pre-releases).
