# Exercise 4 - External Secrets Failure Investigation

## Objective
The objective of this exercise is to investigate, troubleshoot, and resolve an application startup failure in a Kubernetes cluster. The root cause of the failure is that the External Secrets Operator (ESO) is unable to retrieve secret values from AWS Secrets Manager due to authentication/authorization issues. This exercise simulates a real-world production incident and demonstrates the path to diagnosing and restoring the secret synchronization flow.

## Scenario
A containerized application deployed to the Kubernetes cluster fails to start. During analysis, the following conditions are observed:
- The application pod fails to run because the required environment variable `DB_PASSWORD` is missing or cannot be loaded.
- The `ExternalSecret` resource shows a status of `READY=False`.
- The External Secrets Operator controller logs reveal an `AccessDeniedException` when calling the AWS Secrets Manager action `secretsmanager:GetSecretValue`.
- As a result, the target Kubernetes `Secret` containing the database credentials is not created, preventing the deployment from mounting the database password.

## Architecture Overview
The application relies on a decoupled secret management model where secrets are stored securely in AWS Secrets Manager and synchronized into Kubernetes as native secrets:

```
AWS Secrets Manager (database-password)
       │
       ▼ (secretsmanager:GetSecretValue)
External Secrets Operator (Controller in Kubernetes)
       │
       ▼ (Creates/Updates)
Kubernetes Secret (database-secret)
       │
       ▼ (Mounted as env variable DB_PASSWORD)
Application Pod (demo-app)
```

1. **AWS Secrets Manager**: Stores the master database password (`database-password`).
2. **External Secrets Operator**: Reads the `SecretStore` configuration and attempts to pull the secret value using AWS credentials.
3. **Kubernetes Secret**: Created dynamically by the External Secrets Operator matching the values fetched from AWS.
4. **Application**: Loads the native Kubernetes secret key into `DB_PASSWORD` during pod startup.

## Project Structure
The project is structured as follows:
- **[manifests/](file:///e:/games/ex4%20external%20failure/manifests)**: Contains the Kubernetes manifest files.
  - **[namespace.yaml](file:///e:/games/ex4%20external%20failure/manifests/namespace.yaml)**: Defines the isolated `exercise4` namespace for the project.
  - **[serviceaccount.yaml](file:///e:/games/ex4%20external%20failure/manifests/serviceaccount.yaml)**: Defines the service account named `external-secret-sa`.
  - **[secretstore.yaml](file:///e:/games/ex4%20external%20failure/manifests/secretstore.yaml)**: Configures the connection parameters and AWS credential reference for the AP-South-1 region.
  - **[externalsecret.yaml](file:///e:/games/ex4%20external%20failure/manifests/externalsecret.yaml)**: Defines the source secret key (`database-password`) and the target Kubernetes secret name (`database-secret`).
  - **[deployment.yaml](file:///e:/games/ex4%20external%20failure/manifests/deployment.yaml)**: Deploys the `demo-app` using a busybox image that outputs the `DB_PASSWORD` environment variable.
- **[scripts/](file:///e:/games/ex4%20external%20failure/scripts)**: Contains helper scripts for automation.
  - **[create-secret.ps1](file:///e:/games/ex4%20external%20failure/scripts/create-secret.ps1)**: Script to provision the initial AWS Secrets Manager secret.
  - **[verify.ps1](file:///e:/games/ex4%20external%20failure/scripts/verify.ps1)**: Automation script to display statuses of namespace, external secrets, secrets, pods, and logs.
  - **[cleanup.ps1](file:///e:/games/ex4%20external%20failure/scripts/cleanup.ps1)**: Script to tear down the Kubernetes resources, Helm chart, and AWS secret.
- **[docs/](file:///e:/games/ex4%20external%20failure/docs)**: Directory reserved for supplementary documentation.

## Prerequisites
To complete or reproduce this exercise, the following tools must be installed and configured:
- **Docker Desktop**: With Kubernetes enabled.
- **kubectl**: Kubernetes command-line tool.
- **Helm**: Kubernetes package manager (used to install the External Secrets Operator).
- **AWS CLI**: Authenticated to an AWS account with permissions to manage IAM and Secrets Manager.
- **AWS Secrets Manager**: Accessible within the configured AWS account.
- **External Secrets Operator**: Deployed to the Kubernetes cluster.

## Deployment Steps

### 1. Install External Secrets Operator
Add the Helm repository and install the operator:
```powershell
helm repo add external-secrets https://charts.external-secrets.io
helm install external-secrets external-secrets/external-secrets `
  -n external-secrets `
  --create-namespace
```

### 2. Create AWS Secret
Run the script to create the database password in AWS Secrets Manager:
```powershell
.\scripts\create-secret.ps1
```
Or create it manually using the AWS CLI:
```powershell
aws secretsmanager create-secret `
  --name database-password `
  --secret-string '{"DB_PASSWORD":"SuperSecurePassword123"}' `
  --region ap-south-1
```

### 3. Create Kubernetes Secret for AWS credentials
Deploy the AWS access credentials that the `SecretStore` will use:
```powershell
kubectl create secret generic aws-secret `
  -n exercise4 `
  --from-literal=access-key=YOUR_ACCESS_KEY `
  --from-literal=secret-access-key=YOUR_SECRET_KEY
```

### 4. Deploy Namespace
```powershell
kubectl apply -f manifests/namespace.yaml
```

### 5. Deploy SecretStore
```powershell
kubectl apply -f manifests/secretstore.yaml
```

### 6. Deploy ExternalSecret
```powershell
kubectl apply -f manifests/externalsecret.yaml
```

### 7. Deploy Application
```powershell
kubectl apply -f manifests/deployment.yaml
```

### 8. Verify Secret Synchronization
Run the validation script to inspect status:
```powershell
.\scripts\verify.ps1
```

## Verification
You can verify the status of the environment manually using the following commands:

- **Check Pod status**:
  ```bash
  kubectl get pods -n exercise4
  ```
- **Inspect SecretStore status**:
  ```bash
  kubectl get secretstore -n exercise4
  ```
- **Inspect ExternalSecret status**:
  ```bash
  kubectl get externalsecret -n exercise4
  ```
- **Check if Kubernetes Secret was generated**:
  ```bash
  kubectl get secret database-secret -n exercise4
  ```
- **View application logs**:
  ```bash
  kubectl logs deployment/demo-app -n exercise4
  ```
- **View External Secrets Operator controller logs**:
  ```bash
  kubectl logs -n external-secrets -l app.kubernetes.io/name=external-secrets
  ```

## Troubleshooting Guide

| Problem | Possible Cause | Investigation Command | Resolution |
| :--- | :--- | :--- | :--- |
| `ExternalSecret` has `READY=False` | Incorrect secret name in AWS, network issue, or authentication failure. | `kubectl describe externalsecret database-secret -n exercise4` | Check the Event logs in the description for specific error details. |
| `SecretSyncedError` status | The operator cannot fetch the secret from the remote provider. | `kubectl get externalsecret -n exercise4 -o yaml` | Ensure secret name matches AWS Secrets Manager console name. |
| `AccessDeniedException` in logs | The IAM user/role lacks permissions to fetch the secret. | `kubectl logs -n external-secrets -l app.kubernetes.io/name=external-secrets` | Add `secretsmanager:GetSecretValue` permission to the IAM identity. |
| `DB_PASSWORD` missing in Pod | Kubernetes Secret does not exist or deployment did not mount it correctly. | `kubectl get secret database-secret -n exercise4` | Verify the ExternalSecret has successfully synced and is `READY=True`. |
| Kubernetes Secret not created | External Secrets sync is failing or has not triggered yet. | `kubectl describe externalsecret -n exercise4` | Check the controller logs for authentication errors or schema mismatches. |
| Pod in `CrashLoopBackOff` | Environment variable is missing, causing the application entrypoint to crash. | `kubectl describe pod -n exercise4` | Verify secret keys and redeploy the application after secret synchronization. |

## Root Cause Analysis
To isolate the root cause of the external secrets synchronization failure, use the following structured methodology:

1. **Verify AWS IAM Permissions**: Check if the IAM user/role corresponding to the credentials in `aws-secret` has the policy permission `secretsmanager:GetSecretValue` on the target secret ARN.
2. **Verify Kubernetes SecretStore**: Describe the `SecretStore` resource to confirm the status is `Valid`. If invalid, check if `aws-secret` exists in the namespace and has the correct key names (`access-key`, `secret-access-key`).
3. **Verify Secret Configuration**: Inspect the remote reference keys in `externalsecret.yaml` to ensure they match the exact secret name and structure in AWS Secrets Manager.
4. **Verify External Secrets Controller Logs**: If configurations look correct, examine the controller container output for connection timeouts or proxy settings blocking requests to the AWS endpoints.

## Resolution
To resolve the `AccessDeniedException` and restore operation:

1. **Update AWS IAM Policy**: Ensure the IAM policy attached to the access key credentials includes the following permissions:
   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": [
           "secretsmanager:GetSecretValue",
           "secretsmanager:DescribeSecret"
         ],
         "Resource": "arn:aws:secretsmanager:ap-south-1:123456789012:secret:database-password-*"
       }
     ]
   }
   ```
2. **Restart the External Secrets Controller**: Forces a prompt evaluation of the external secret:
   ```bash
   kubectl rollout restart deployment external-secrets -n external-secrets
   ```
3. **Confirm Sync Status**: Verify that the `ExternalSecret` transitions to `READY=True`:
   ```bash
   kubectl get externalsecret database-secret -n exercise4
   ```

## Key Learnings
- **External Secrets Operator (ESO)**: Learned how ESO abstracts secret retrieval, allowing Kubernetes to integrate natively with external secret vaults.
- **AWS Secrets Manager**: Gained experience managing secrets, reading secret values programmatically, and structuring credentials securely.
- **IAM Permissions**: Discovered the critical role of fine-grained IAM policies (`secretsmanager:GetSecretValue`) and how missing permissions disrupt orchestration pipelines.
- **Kubernetes Secret Synchronization**: Understood the lifecycle of `SecretStore` and `ExternalSecret` resources and how they map to native Kubernetes secrets.
- **DevOps Troubleshooting Methodology**: Established a structured path to diagnose complex Kubernetes integrations by systematically checking IAM permissions, controller logs, resource descriptions, and application behavior.
# ex4-External-failure
# ex4-External-failure
