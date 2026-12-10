# Read-only service principal for the Symetri Azure connector.
#
# Creates what docs/azure-service-principal-setup-guide.mdx (Symetri frontend) walks
# through in the portal:
#   - App registration "symetri-scanner" and its service principal
#   - A client secret
#   - Azure Service Management "user_impersonation" API permission
#   - The built-in "Reader" role on the subscription
#
# plus the rest of what the Symetri scanner (Prowler) needs for a full Azure scan,
# all read-only. Each can be turned off:
#   - Microsoft Graph application permissions AuditLog.Read.All, Directory.Read.All and
#     Policy.Read.All, with admin consent (enable_entra_checks)
#   - Built-in "Key Vault Reader" on the subscription (enable_key_vault_checks)
#   - A custom role with Prowler's "ProwlerRole" actions (enable_app_service_checks)
#
# Works in Azure (public), Azure Government, Azure Government (DoD) and Azure China:
# set azure_cloud to the same value you choose in the Symetri connector form.

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}

# ---------------------------------------------------------------------------
# Inputs
# ---------------------------------------------------------------------------

# Cloud your tenant is in. Same values as the "Azure Cloud" field of the Symetri
# connector form: public, usgov (Azure Government), usgovdod (Azure Government DoD),
# china (Azure China, 21Vianet).
variable "azure_cloud" {
  description = "Cloud your tenant is in: public, usgov, usgovdod or china. Choose the same cloud in the Symetri connector form."
  type        = string
  default     = "public"

  validation {
    condition     = contains(["public", "usgov", "usgovdod", "china"], var.azure_cloud)
    error_message = "azure_cloud must be one of: public, usgov, usgovdod, china."
  }
}

# Subscription Symetri scans. Enter the same ID in the Symetri connector form.
variable "subscription_id" {
  description = "ID of the subscription Symetri scans. Enter the same ID in the Symetri connector form."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be a subscription GUID, e.g. 00000000-0000-0000-0000-000000000000."
  }
}

# Leave empty to use the tenant you are signed in to (az login).
variable "tenant_id" {
  description = "Directory (tenant) ID. Leave empty to use the tenant of your az login session."
  type        = string
  default     = null

  validation {
    condition     = var.tenant_id == null || can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.tenant_id))
    error_message = "tenant_id must be a tenant GUID, or left unset."
  }
}

variable "app_display_name" {
  description = "Display name of the app registration and service principal."
  type        = string
  default     = "symetri-scanner"
}

# How long the client secret is valid. Rotate it in Symetri before it expires:
# `terraform apply -replace=time_rotating.client_secret` makes a new one.
variable "client_secret_expiry_months" {
  description = "Months until the client secret expires (1-24)."
  type        = number
  default     = 12

  validation {
    condition     = var.client_secret_expiry_months >= 1 && var.client_secret_expiry_months <= 24 && floor(var.client_secret_expiry_months) == var.client_secret_expiry_months
    error_message = "client_secret_expiry_months must be a whole number from 1 to 24."
  }
}

# Microsoft Entra ID checks: users and MFA registration, conditional access, security
# defaults, authorization and authentication-method policies, directory roles, apps.
# Granting the admin consent needs Privileged Role Administrator or Global Administrator.
variable "enable_entra_checks" {
  description = "Grant the read-only Microsoft Graph application permissions (with admin consent) the Entra ID checks need."
  type        = bool
  default     = true
}

# Key rotation policy checks. Key Vault Reader reads key, secret and certificate
# metadata only: never secret values or key material. Applies to vaults that use the
# Azure RBAC permission model; vaults on access policies need a "List" key permission
# in their own access policy instead.
variable "enable_key_vault_checks" {
  description = "Assign the built-in Key Vault Reader role (metadata only) on the subscription."
  type        = bool
  default     = true
}

# Four Function App checks (access keys, Application Insights, FTPS, runtime version).
# These actions change nothing, but they return Function App host keys and App Service
# app settings and connection strings, which can hold secrets.
variable "enable_app_service_checks" {
  description = "Create and assign a custom role with the Function App key and App Service settings list actions."
  type        = bool
  default     = true
}

variable "app_service_role_name" {
  description = "Name of the custom role made when enable_app_service_checks is true. Must be unique in the tenant."
  type        = string
  default     = "Symetri Scanner App Service Reader"
}

# ---------------------------------------------------------------------------
# Providers
# ---------------------------------------------------------------------------

locals {
  # azure_cloud -> provider environment names.
  # Azure Government DoD shares Resource Manager with Azure Government
  # (management.usgovcloudapi.net) but has its own Graph host (dod-graph.microsoft.us).
  clouds = {
    public   = { azurerm = "public", azuread = "global" }
    usgov    = { azurerm = "usgovernment", azuread = "usgovernmentl4" }
    usgovdod = { azurerm = "usgovernment", azuread = "usgovernmentl5" }
    china    = { azurerm = "china", azuread = "china" }
  }
  cloud = local.clouds[var.azure_cloud]

  subscription_scope = "/subscriptions/${var.subscription_id}"

  # Microsoft Graph application permissions for the Entra ID checks (all read-only).
  # Their IDs differ between clouds, so they are looked up by name below.
  graph_permissions = var.enable_entra_checks ? toset([
    "AuditLog.Read.All",  # MFA registration details, users' last sign-in
    "Directory.Read.All", # users, groups, directory roles, apps, domains, group settings
    "Policy.Read.All",    # conditional access, security defaults, authorization and auth-method policies
  ]) : toset([])
}

provider "azurerm" {
  features {}

  environment     = local.cloud.azurerm
  subscription_id = var.subscription_id
  tenant_id       = var.tenant_id

  # Only a role assignment is made here; don't register resource providers.
  resource_provider_registrations = "none"
}

provider "azuread" {
  environment = local.cloud.azuread
  tenant_id   = var.tenant_id
}

data "azuread_client_config" "current" {}

# ---------------------------------------------------------------------------
# App registration, service principal and client secret
# ---------------------------------------------------------------------------

# Well-known first-party application IDs (the same in every cloud).
data "azuread_application_published_app_ids" "well_known" {}

# Azure Service Management, to look up its "user_impersonation" scope ID.
data "azuread_service_principal" "azure_service_management" {
  client_id = data.azuread_application_published_app_ids.well_known.result["AzureServiceManagement"]
}

# Microsoft Graph in this tenant, to look up its application permission (app role) IDs.
data "azuread_service_principal" "microsoft_graph" {
  client_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
}

resource "azuread_application" "symetri" {
  display_name     = var.app_display_name
  sign_in_audience = "AzureADMyOrg" # Accounts in this organizational directory only
  owners           = [data.azuread_client_config.current.object_id]

  # API permissions -> Azure Service Management -> Delegated -> user_impersonation
  required_resource_access {
    resource_app_id = data.azuread_application_published_app_ids.well_known.result["AzureServiceManagement"]

    resource_access {
      id   = data.azuread_service_principal.azure_service_management.oauth2_permission_scope_ids["user_impersonation"]
      type = "Scope"
    }
  }

  # API permissions -> Microsoft Graph -> Application permissions (enable_entra_checks)
  dynamic "required_resource_access" {
    for_each = length(local.graph_permissions) > 0 ? [1] : []

    content {
      resource_app_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]

      dynamic "resource_access" {
        for_each = local.graph_permissions

        content {
          id   = data.azuread_service_principal.microsoft_graph.app_role_ids[resource_access.value]
          type = "Role"
        }
      }
    }
  }
}

resource "azuread_service_principal" "symetri" {
  client_id = azuread_application.symetri.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

# Sets the secret's expiry. Replacing it (see client_secret_expiry_months) rotates the secret.
resource "time_rotating" "client_secret" {
  rotation_months = var.client_secret_expiry_months
}

resource "azuread_application_password" "symetri" {
  application_id = azuread_application.symetri.id
  display_name   = "symetri-scanner-client-secret"
  end_date       = time_rotating.client_secret.rotation_rfc3339

  rotate_when_changed = {
    rotation = time_rotating.client_secret.id
  }
}

# ---------------------------------------------------------------------------
# Read-only access to the subscription
# ---------------------------------------------------------------------------

resource "azurerm_role_assignment" "reader" {
  scope                = local.subscription_scope
  role_definition_name = "Reader"
  principal_id         = azuread_service_principal.symetri.object_id
  principal_type       = "ServicePrincipal"

  # A new service principal can take a few minutes to replicate; principal_type
  # lets the assignment go through without waiting for it.
  skip_service_principal_aad_check = true
}

# Admin consent for the Microsoft Graph application permissions above.
resource "azuread_app_role_assignment" "microsoft_graph" {
  for_each = local.graph_permissions

  app_role_id         = data.azuread_service_principal.microsoft_graph.app_role_ids[each.value]
  principal_object_id = azuread_service_principal.symetri.object_id
  resource_object_id  = data.azuread_service_principal.microsoft_graph.object_id
}

resource "azurerm_role_assignment" "key_vault_reader" {
  count = var.enable_key_vault_checks ? 1 : 0

  scope                            = local.subscription_scope
  role_definition_name             = "Key Vault Reader"
  principal_id                     = azuread_service_principal.symetri.object_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

# Same actions as Prowler's permissions/prowler-azure-custom-role.json ("ProwlerRole").
resource "azurerm_role_definition" "app_service_reader" {
  count = var.enable_app_service_checks ? 1 : 0

  name              = var.app_service_role_name
  scope             = local.subscription_scope
  description       = "Read-only checks the Reader role doesn't cover: lists Function App host keys and App Service app settings. Changes nothing. Used by the Symetri scanner."
  assignable_scopes = [local.subscription_scope]

  permissions {
    actions = [
      "Microsoft.Web/sites/host/listkeys/action",
      "Microsoft.Web/sites/config/list/Action",
    ]
    not_actions = []
  }
}

resource "azurerm_role_assignment" "app_service_reader" {
  count = var.enable_app_service_checks ? 1 : 0

  scope                            = local.subscription_scope
  role_definition_id               = azurerm_role_definition.app_service_reader[0].role_definition_resource_id
  principal_id                     = azuread_service_principal.symetri.object_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

# ---------------------------------------------------------------------------
# Values for the Symetri connector form
# ---------------------------------------------------------------------------

output "azure_cloud" {
  description = "Azure Cloud to choose in the Symetri connector form."
  value       = var.azure_cloud
}

output "tenant_id" {
  description = "Tenant ID for the Symetri connector form."
  value       = data.azuread_client_config.current.tenant_id
}

output "client_id" {
  description = "Client ID for the Symetri connector form."
  value       = azuread_application.symetri.client_id
}

output "client_secret" {
  description = "Client secret for the Symetri connector form. Read it with: terraform output -raw client_secret"
  value       = azuread_application_password.symetri.value
  sensitive   = true
}

output "client_secret_expires" {
  description = "When the client secret expires. Rotate it in Symetri before then."
  value       = azuread_application_password.symetri.end_date
}

output "subscription_id" {
  description = "Subscription ID for the Symetri connector form."
  value       = var.subscription_id
}
