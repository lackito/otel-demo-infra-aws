# AWS operations

[Overview](../README.md) · [Architecture](ARCHITECTURE.md)

Run commands from `otel-demo-infra-aws` unless another directory is named.
The examples use region `us-east-1`. Review the environment settings before
provisioning.

## Prerequisites

Install Terraform, AWS CLI, kubectl, Helm, Make, and Python 3.
Check the active account:

```bash
aws sts get-caller-identity
```

The S3 backend must exist before layers 02–04 initialize. Its configuration is
in `terraform/01-bootstrap`; retain this shared backend during routine teardown.
Layer 04 also requires the account-wide GitHub OIDC provider. See the
[application setup guide](../terraform/04-applications/README.md#release-credentials).

## Deploy

For each layer below, run `init`, review `plan`, then `apply`, in order:

```bash
terraform -chdir=terraform/02-infrastructure/environments/dev init
terraform -chdir=terraform/02-infrastructure/environments/dev plan
terraform -chdir=terraform/02-infrastructure/environments/dev apply
```

Configure the context after layer 02:

```bash
aws eks update-kubeconfig \
  --region us-east-1 --name otel-demo-aws-dev --alias otel-demo-aws
kubectl --context otel-demo-aws get nodes
```

Install the platform and then register the application:

```bash
terraform -chdir=terraform/03-platform/environments/dev init
terraform -chdir=terraform/03-platform/environments/dev plan
terraform -chdir=terraform/03-platform/environments/dev apply
terraform -chdir=terraform/04-applications/environments/dev init
terraform -chdir=terraform/04-applications/environments/dev plan
terraform -chdir=terraform/04-applications/environments/dev apply
```

Keep the layers separate: the Argo CD CRDs installed by 03 must exist before
Terraform can plan 04. New ECR repositories are empty. Configure release
credentials, then run the AWS release workflows for **Ad, Product Catalog, and
Recommendation** from `main` in `otel-demo-apps`. To restore existing tags,
first verify that apps `main` matches all three GitOps image SHAs. When the
repositories and tags match, promotion succeeds without a GitOps commit.
See [release setup](../terraform/04-applications/README.md).

## Validate the deployment

```bash
make application-validate
```

The command waits for `otel-demo-aws` to be `Synced` and `Healthy`, checks all
Deployment rollouts and three stable health samples, then prints pods and all
three custom service images and image IDs. It is read-only. Set
`AWS_CLUSTER_CONTEXT=<context>` to use a different EKS context.

To verify a release:

1. Find its source commit SHA and image URI in the successful AWS release job.
2. Match that full SHA with the service's ECR tag and GitOps image override.
3. Check Argo CD is synced to the GitOps revision containing those overrides.
4. Match each deployed image reference to its override. Resolve its tag in ECR
   for this build and compare the digest in the pod's image ID. For a tag that
   points directly to a manifest, compare its manifest digest. For an OCI index,
   check both the index digest and the child manifest digest for the node's OS
   and architecture. Record which one matches.

Exercise the store, then check Ad, Product Catalog, and Recommendation traces
in Jaeger and metrics in Grafana. OpenSearch is disabled in AWS. Use
`kubectl logs` for container logs.

### EKS 1.37 fresh deployment acceptance

Two fresh deployments of layers 02 → 03 → 04 succeeded. An in-place upgrade
of an existing EKS 1.33 cluster was outside the test scope. EKS reported
1.37.1 with four Ready workers. AWS Load Balancer Controller v3.7.0 elected
a leader and had healthy replicas. Argo CD used Helm chart 10.20.2.

All three AWS release workflows republished the existing GitOps image tags.
During the second deployment, rebuilding the same Git SHA tag produced a
different OCI image digest. Kubelets retried the pulls and recovered from
`ImagePullBackOff`. All 29 Deployments passed validation. Argo CD reported
Synced and Healthy on three consecutive checks.

Storefront browsing and checkout succeeded. Prometheus metrics, Grafana
visualizations and Jaeger traces were visible. Grafana memory was stable
during the observation window. Nonblocking observations included one
load-generator restart, a Jaeger scrape failure and missing parent spans.

A temporary internet-facing ALB with restricted inbound access and healthy IP
targets returned HTTP 200. The controller removed the ALB, target group,
TargetGroupBinding and both controller-created security groups. A transient
`DependencyViolation` during security group deletion cleared on reconciliation.
Terraform teardown completed successfully.

## Open the application

Keep this command running in a separate terminal:

```bash
kubectl --context otel-demo-aws \
  -n opentelemetry-demo port-forward svc/frontend-proxy 8080:8080
```

Open the store at `http://localhost:8080`, Grafana at
`http://localhost:8080/grafana/`, or Jaeger at
`http://localhost:8080/jaeger/ui/`.

For Argo CD, retrieve the initial password:

```bash
kubectl --context otel-demo-aws -n argocd \
  get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 --decode
echo
```

Then keep this running in another terminal:

```bash
kubectl --context otel-demo-aws \
  -n argocd port-forward svc/argocd-server 18080:80
```

Open `http://localhost:18080` and sign in as `admin` with that password, unless
you have changed it. The AWS Argo CD values use HTTP behind the service.

## Troubleshooting

For an image pull failure, inspect events and confirm the exact tag exists in
ECR. After rebuilding the infrastructure, publish all three images again.

```bash
kubectl --context otel-demo-aws \
  -n opentelemetry-demo get events --sort-by=.lastTimestamp
```

For a skipped AWS release, check the workflow runs on `main` and the repository
variable `AWS_RELEASES_ENABLED` is `true`. For access denied, compare its OIDC
claims and role ARN with layer 04's output. For a stalled Argo sync, inspect the
Application's sync errors and GitOps revision before changing workloads.

## Tear down

Set `AWS_RELEASES_ENABLED=false` in `otel-demo-apps` to stop automatic AWS
publishing while the environment is down. Destroy in this order:

```bash
terraform -chdir=terraform/04-applications/environments/dev destroy
terraform -chdir=terraform/03-platform/environments/dev destroy
terraform -chdir=terraform/02-infrastructure/environments/dev destroy
```

Layer 04's Application finalizer lets Argo CD remove the demo workloads; its
ECR `force_delete` setting removes stored images. Keep Argo CD running until
04 finishes. Retained Argo CD CRDs reported by Helm are expected and disappear
when EKS is deleted. Retain the shared layer-01 backend and GitHub OIDC provider.
