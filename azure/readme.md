# Azure Read-Only Service Principal for Symetri (Terraform)

This Terraform creates a read-only identity Symetri uses to scan your Azure subscription. It does the same thing as the portal steps in the Symetri **Azure Service Principal Setup Guide**:

| Resource | What it is |
| --- | --- |
| App registration `symetri-scanner` | The application identity (single tenant: "Accounts in this organizational directory only"). |
| Service principal | The identity that signs in and gets the roles. |
| Client secret `symetri-scanner-client-secret` | The credential you give Symetri. Valid for 12 months by default. |
| API permission | Azure Service Management: `user_impersonation` (delegated). |
| Role assignment | Built-in **Reader** role on the subscription. Read-only: it can't change or delete anything. |

It also grants the rest of what the Symetri scanner needs for a full Azure scan. Everything is read-only, and you can turn each item off:

| Variable (default `true`) | What it adds | Checks that need it |
| --- | --- | --- |
| `enable_entra_checks` | Microsoft Graph **application** permissions `AuditLog.Read.All`, `Directory.Read.All` and `Policy.Read.All`, with admin consent. | Microsoft Entra ID checks: users and MFA registration, conditional access, security defaults, authorization and authentication-method policies, directory roles, app registrations. |
| `enable_key_vault_checks` | Built-in **Key Vault Reader** role on the subscription. It reads key, secret and certificate metadata, never secret values or key material. | Key rotation policy checks. |
| `enable_app_service_checks` | Custom role **Symetri Scanner App Service Reader** (`app_service_role_name`) on the subscription, with two actions: `Microsoft.Web/sites/host/listkeys/action` and `Microsoft.Web/sites/config/list/Action`. These are the same actions as Prowler's `ProwlerRole`. | 4 Function App checks: access keys, Application Insights, FTPS, runtime version. |

If you turn one off, the checks that need it don't run and the rest of the scan still works.

> **About the App Service role:** its two actions change nothing, but they return Function App host keys and the app settings and connection strings of App Service apps, which can contain secrets. Set `enable_app_service_checks = false` if Symetri shouldn't be able to read them.

> **Key Vaults on access policies:** Key Vault Reader only covers vaults that use the **Azure role-based access control** permission model. For a vault that uses **Vault access policy**, add an access policy for `symetri-scanner` with the **List** key permission, or its key rotation checks can't run.

It works in every cloud the Symetri connector supports:

| `azure_cloud` | Cloud | Portal | `az cloud set --name` |
| --- | --- | --- | --- |
| `public` (default) | Azure (public) | portal.azure.com | `AzureCloud` |
| `usgov` | Azure Government | portal.azure.us | `AzureUSGovernment` |
| `usgovdod` | Azure Government (DoD) | portal.azure.us | `AzureUSGovernment` |
| `china` | Azure China (21Vianet) | portal.azure.cn | `AzureChinaCloud` |

## Prerequisites

- Terraform 1.5 or later
- Azure CLI (`az`)
- In Microsoft Entra ID:
  - permission to create app registrations (for example the **Application Developer** role, or the default setting that lets users register applications)
  - **Privileged Role Administrator** or **Global Administrator**, to grant admin consent for the Microsoft Graph application permissions. You don't need this with `enable_entra_checks = false`.
- On the subscription: **Owner** or **User Access Administrator**, to create the custom role and assign roles. **Contributor** isn't enough. With `enable_app_service_checks = false` (no custom role), **Role Based Access Control Administrator** is enough too.

## Deployment Steps

### 1. Sign in to your cloud

Point the Azure CLI at your cloud (see the table above), then sign in. Terraform uses this session.

```bash
az cloud set --name AzureUSGovernment   # or AzureCloud / AzureChinaCloud
az login
az account set --subscription <subscription-id>
```

### 2. Set your values

Copy `terraform.tfvars.example` to `terraform.tfvars` and fill it in. Don't commit `terraform.tfvars`.

| Variable | Required | What it is |
| --- | --- | --- |
| `subscription_id` | Yes | The subscription Symetri scans. |
| `azure_cloud` | No (default `public`) | `public`, `usgov`, `usgovdod` or `china`. Choose the same cloud in the Symetri connector form. |
| `tenant_id` | No | Defaults to the tenant of your `az login` session. |
| `app_display_name` | No (default `symetri-scanner`) | Name of the app registration. |
| `client_secret_expiry_months` | No (default `12`) | How long the client secret is valid, 1 to 24 months. |
| `enable_entra_checks` | No (default `true`) | Microsoft Graph read permissions with admin consent. See the table at the top. |
| `enable_key_vault_checks` | No (default `true`) | Key Vault Reader role. |
| `enable_app_service_checks` | No (default `true`) | Custom App Service role. |
| `app_service_role_name` | No (default `Symetri Scanner App Service Reader`) | Name of the custom role. It must be unique in the tenant. |

For Azure Government, for example:

```hcl
azure_cloud     = "usgov"
subscription_id = "<subscription-id>"
```

You can also pass values on the command line (`-var="azure_cloud=usgov"`) or enter them when Terraform asks.

### 3. Initialize, review and apply

```bash
terraform init
terraform plan
terraform apply
```

Type `yes` when Terraform asks to create the resources.

### 4. Add the connector in Symetri

Terraform prints the values for the connector form. The client secret is hidden; print it with:

```bash
terraform output -raw client_secret
```

In Symetri, go to **Connectors** → **Add Connector** → **Azure** and enter:

| Symetri field | Terraform output |
| --- | --- |
| Azure Cloud | `azure_cloud` |
| Client ID | `client_id` |
| Client Secret | `client_secret` |
| Tenant ID | `tenant_id` |
| Subscription ID | `subscription_id` |

Then test the connection and save the connector.

> **Keep the Terraform state private.** The state (`terraform.tfstate`) holds the client secret. Keep it on your machine, or in a remote backend with restricted access. Never commit it. The `.gitignore` here excludes it.

### 5. Verify

In your cloud's portal:

- **App registrations** → `symetri-scanner`: the client ID matches `client_id`. Under **API permissions**, Azure Service Management `user_impersonation` is listed and, with `enable_entra_checks`, Microsoft Graph `AuditLog.Read.All`, `Directory.Read.All` and `Policy.Read.All` show **Granted for <your tenant>**.
- **Subscriptions** → your subscription → **Access control (IAM)** → **Role assignments**: `symetri-scanner` has **Reader**, plus **Key Vault Reader** and **Symetri Scanner App Service Reader** unless you turned them off.

## Rotating the client secret

The secret expires on the date in `terraform output client_secret_expires`. Before then, create a new one:

```bash
terraform apply -replace=time_rotating.client_secret
```

This replaces the secret. Update the client secret in Symetri right away, because the old secret stops working.

If you run `terraform apply` after the secret has expired, Terraform creates a new one automatically. Update it in Symetri too.

## Azure Government (DoD)

DoD tenants sign in through Azure Government (`az cloud set --name AzureUSGovernment`) and use the Azure Government Resource Manager. Microsoft Graph is different: it's at `dod-graph.microsoft.us`. Setting `azure_cloud = "usgovdod"` points the app-registration steps at that Graph endpoint.

Microsoft Graph permission IDs aren't the same in every cloud, so Terraform looks them up by name in your tenant. Nothing needs to change for Azure Government, DoD or China.

## Files in this Directory

- `main.tf` - Providers, variables, resources and outputs
- `terraform.tfvars.example` - Example values; copy to `terraform.tfvars`
- `.terraform.lock.hcl` - Provider version lock
- `.gitignore` - Keeps state, plans and `terraform.tfvars` out of git

## Cleanup

To remove the app registration, its secret, the Microsoft Graph consent, the role assignments and the custom role, run:

```bash
terraform destroy
```

Then delete the Azure connector in Symetri, because its credentials stop working.
