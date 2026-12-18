# Screenshots

| File | Content |
| --- | --- |
| `01-dockerhub-images.png` | Docker Hub repositories with the pushed images |
| `02-github-actions-build-and-deploy.png` | Successful CI/CD run (GitHub Actions, used instead of Travis CI - see main README) |
| `03-kubectl-get-pods.png` | `kubectl get pods` - all pods with STATUS `Running` |
| `04-kubectl-describe-services.txt` | `kubectl describe services` - includes the `reverseproxy` LoadBalancer service, no sensitive values |
| `05-kubectl-describe-hpa.txt` | `kubectl describe hpa` - autoscaling on CPU usage for `backend-feed` and `backend-user` |
| `06-kubectl-logs-backend-user.txt` | `kubectl logs <pod>` of a `backend-user` pod showing logged user activity (registration, logins) |
| `07-kubectl-top-nodes.png` | `kubectl top nodes` - metrics-server working (CPU metrics used by the HPA) |

Note: the outputs of `kubectl describe services`, `kubectl describe hpa` and `kubectl logs`
are too long to fit in a single readable screenshot, so they are provided as the full,
unedited text output copied from the AWS CloudShell terminal.
