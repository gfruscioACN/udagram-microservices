# Udagram - Monolith to Microservices

Udagram is a simple cloud application: users can register, log in, see the feed and post photos.
In this project the original monolithic application has been refactored into microservices,
containerized with Docker, built and pushed by a CI/CD pipeline and deployed on a Kubernetes
cluster on AWS (EKS).

## Note for the reviewer - CI/CD with GitHub Actions instead of Travis CI
The Travis CI pipeline definition is included in `.travis.yml` (same build and deploy steps); the screenshot shows the equivalent pipeline executed with GitHub Actions.
The CI/CD pipeline uses **GitHub Actions instead of Travis CI**, because Travis CI now requires
a credit card to activate even its free plan and I do not have one available.
The pipeline does exactly what the Travis pipeline is asked to do: on every push to `main`
it builds the Docker images of the four services and deploys (pushes) them to Docker Hub.

- Pipeline definition: [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml)
- Docker Hub credentials are stored as GitHub repository secrets
  (`DOCKER_USERNAME`, `DOCKER_PASSWORD`), never in the code.
- A screenshot of a successful run is in the `screenshots` folder.

## Architecture

| Service | Folder | Docker image | Description |
| --- | --- | --- | --- |
| backend-feed | `udagram-api-feed` | `gfruscio93/udagram-api-feed` | `/api/v0/feed` REST API |
| backend-user | `udagram-api-user` | `gfruscio93/udagram-api-user` | `/api/v0/users` REST API (register, login) |
| frontend | `udagram-frontend` | `gfruscio93/udagram-frontend` | Ionic/Angular web app served by nginx |
| reverseproxy | `udagram-reverseproxy` | `gfruscio93/reverseproxy` | nginx reverse proxy, the only public entry point |

The reverse proxy routes `/api/v0/feed` to `backend-feed`, `/api/v0/users` to `backend-user`
and everything else to `frontend`. Data is stored in an AWS RDS PostgreSQL database and
images in an S3 bucket.

## Containers and microservices

- `/feed` and `/user` are two independent Node.js/Express projects, each with its own
  `package.json`, source code and `Dockerfile`.
- Each of the four services has its own `Dockerfile` (and `.dockerignore`).

## Kubernetes deployment (`udagram-deployment/`)

- One Deployment and one Service per microservice.
- Every Deployment runs **2 replicas** (`replicas: 2`).
- `hpa.yaml` defines Horizontal Pod Autoscalers for `backend-feed` and `backend-user`
  based on **CPU usage** (target 70%, 2 to 4 replicas).
- Only the `reverseproxy` service is exposed with a LoadBalancer; the other services are ClusterIP.
- Non-confidential configuration is in `env-configmap.yaml`.
- **No credentials are stored in the repository**: the database username/password and the
  JWT secret are generated at deploy time and stored in the Kubernetes Secret `env-secret`
  (created by `deploy.sh`), so they are never exposed by `kubectl describe services`.

### How to deploy

From AWS CloudShell (region `us-east-1`), in the repository root:

```bash
bash udagram-deployment/deploy.sh    # creates S3, RDS, EKS and deploys the app
bash udagram-deployment/cleanup.sh   # deletes all the AWS resources
```

## Logging

Both backend services log every API call (timestamp, service, method, path, status code,
duration), plus explicit messages for user activity (user registered, user logged in,
feed item created). They can be seen with `kubectl logs <pod name>`.

## Screenshots

The `screenshots` folder contains:

- Docker Hub showing the pushed images
- GitHub Actions showing a successful build and deploy run (instead of Travis CI)
- `kubectl get pods`
- `kubectl describe services`
- `kubectl describe hpa`
- `kubectl logs <pod name>` of a backend pod showing user activity
