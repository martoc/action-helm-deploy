[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

# action-helm-deploy

A GitHub Action that deploys Helm charts from OCI registries to Kubernetes clusters. This action renders Helm templates and applies the resulting Kubernetes manifests using `kubectl`.

## Features

- Deploy Helm charts from OCI registries (GCP Artifact Registry, AWS ECR) to GKE, EKS and AKS
- Automatic authentication with GCP using Workload Identity Federation or AWS using OIDC
- Pass custom values and environment-specific configurations
- Support for versioned deployments with `appVersion`
- Generates and applies Kubernetes manifests in a single step

## Prerequisites

Before using this action, ensure the following tools are available in your workflow:

| Tool | Purpose |
|------|---------|
| `helm` | Helm chart templating |
| `kubectl` | Kubernetes manifest deployment |

### For GCP Artifact Registry

- A GCP service account with permissions to read from Artifact Registry and access GKE
- Workload Identity Federation configured for GitHub Actions

### For AWS ECR

- An IAM role configured for GitHub OIDC with permissions for:
  - **ECR**: Read access to pull Helm charts from the registry (e.g., `ecr:GetAuthorizationToken`, `ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer`)
  - **EKS**: Access to describe and connect to the cluster (e.g., `eks:DescribeCluster`)

## Quick Start

### GCP Artifact Registry

```yaml
- name: Deploy Helm Chart
  uses: martoc/action-helm-deploy@v0
  with:
    registry: gcp
    region: europe-west2
    repository_name: helm-charts
    gcp_project_id: my-project-id
    workload_identity_provider: ${{ secrets.GCP_WORKLOAD_IDENTITY_PROVIDER }}
    service_account: ${{ secrets.GCP_SERVICE_ACCOUNT }}
    cluster_name: my-cluster
    chart_name: my-application
    chart_version: 1.0.0
    chart_value_file: ./values/production.yaml
    environment: production
    version: ${{ github.sha }}
```

### AWS ECR

```yaml
- name: Deploy Helm Chart
  uses: martoc/action-helm-deploy@v0
  with:
    registry: aws
    region: eu-west-1
    repository_name: helm-charts
    aws_role_arn: ${{ secrets.AWS_ROLE_ARN }}
    cluster_name: my-cluster
    chart_name: my-application
    chart_version: 1.0.0
    chart_value_file: ./values/production.yaml
    environment: production
    version: ${{ github.sha }}
```

### Azure (AKS, chart from AWS ECR)

The chart stays in ECR; only the cluster is on Azure. The action assumes `aws_role_arn_registry`
in `chart_registry_region` to pull the chart, logs in to Entra ID by OIDC, and writes an AKS
kubeconfig converted with kubelogin (the clusters use Entra ID with local accounts disabled).
The identity needs a Kubernetes RBAC role on the cluster, such as
*Azure Kubernetes Service RBAC Cluster Admin*.

```yaml
- name: Deploy Helm Chart
  uses: martoc/action-helm-deploy@v0
  with:
    registry: azure
    region: swedencentral
    repository_name: common
    aws_role_arn_registry: ${{ vars.AWS_ROLE_ARN_DEPLOYMENTS }}
    azure_client_id: ${{ vars.AZURE_CLIENT_ID_NODALS_AI_PROD }}
    azure_tenant_id: ${{ vars.AZURE_TENANT_ID }}
    azure_subscription_id: ${{ vars.AZURE_SUBSCRIPTION_ID_NODALS_AI_PROD }}
    cluster_name: main
    chart_name: workload
    chart_version: 3.9.0
    chart_value_file: cloud/azure/nodals-ai-prod/swedencentral/main.yaml
    environment: nodals-ai-prod
    version: 1.2.3
```

## Inputs

| Input | Required | Default | Description |
|-------|----------|---------|-------------|
| `registry` | **Yes** | - | Cloud to deploy to. Valid values: `gcp`, `aws`, `azure` |
| `region` | **Yes** | - | Cloud region (e.g., `europe-west2`, `eu-west-1`) |
| `repository_name` | **Yes** | - | Name of the registry repository |
| `gcp_project_id` | No | `""` | Google Cloud Project ID (required for GCP registry) |
| `workload_identity_provider` | No | `""` | Workload Identity Provider (required for GCP registry) |
| `service_account` | No | `""` | Service Account email (required for GCP registry) |
| `cluster_name` | No | `""` | Kubernetes cluster name (required for GCP and AWS registries) |
| `aws_role_arn` | No | `""` | AWS IAM Role ARN for OIDC authentication (required for AWS registry) |
| `chart_name` | **Yes** | - | Name of the Helm chart to deploy |
| `chart_version` | **Yes** | - | Version of the Helm chart |
| `chart_value_file` | **Yes** | - | Path to the Helm values file, or several, one per line, applied in order |
| `environment` | No | `""` | Environment name (e.g., `dev`, `staging`, `production`) |
| `version` | No | `""` | Application version, passed as `appVersion` to the Helm chart |
| `chart_registry_region` | No | `eu-central-1` | ECR region holding the chart, for `azure` |
| `azure_client_id` | No | `""` | Entra ID identity client id (required for `azure`) |
| `azure_tenant_id` | No | `""` | Entra ID tenant id (required for `azure`) |
| `azure_subscription_id` | No | `""` | Azure subscription id (required for `azure`) |
| `azure_resource_group` | No | `rg-aks-<region>` | Resource group of the AKS cluster |

## How It Works

### GCP Artifact Registry

1. **Setup**: Sets up Cloud SDK and authenticates using Workload Identity Federation
2. **GKE Credentials**: Configures kubectl with GKE cluster credentials
3. **Registry Login**: Logs into GCP Artifact Registry using `gcloud auth print-access-token`
4. **Template Rendering**: Uses `helm template` to render the chart with:
   - Values from the specified values file
   - Custom values: `appVersion`, `environment`, `gcpProjectId`, `region`
5. **Artifact Storage**: Stores the generated `deployment.yaml` as a workflow artifact (30-day retention)
6. **Deployment**: Applies the generated `deployment.yaml` manifest using `kubectl apply`

### AWS ECR

1. **Authentication**: Configures AWS credentials using OIDC
2. **EKS Credentials**: Configures kubectl with EKS cluster credentials using `aws eks update-kubeconfig`
3. **Registry Login**: Logs into AWS ECR using `aws ecr get-login-password`
4. **Template Rendering**: Uses `helm template` to render the chart with:
   - Values from the specified values file
   - Custom values: `appVersion`, `environment`, `region`
5. **Artifact Storage**: Stores the generated `deployment.yaml` as a workflow artifact (30-day retention)
6. **Deployment**: Applies the generated `deployment.yaml` manifest using `kubectl apply`

## Helm Values

The action automatically sets the following values when rendering the Helm template:

### GCP Registry

```yaml
appVersion: <version input>
environment: <environment input>
gcpProjectId: <gcp_project_id input>
region: <region input>
```

### AWS Registry

```yaml
appVersion: <version input>
environment: <environment input>
region: <region input>
```

Ensure your Helm chart templates can consume these values.

## Documentation

For more detailed documentation, see:

- [Usage Examples](./docs/USAGE.md)
- [Code Style](./docs/CODESTYLE.md)
- [Troubleshooting](./docs/TROUBLESHOOTING.md)
- [Contributing](./.github/CONTRIBUTING.md)
- [Security Policy](./.github/SECURITY.md)

## Licence

This project is licenced under the MIT Licence - see the [LICENCE](LICENSE) file for details.
