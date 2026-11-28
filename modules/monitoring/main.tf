resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.5 # plafond de coût
  tags                = var.tags
}

resource "azurerm_application_insights" "this" {
  name                = "appi-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  workspace_id        = azurerm_log_analytics_workspace.this.id
  application_type    = "web"
  tags                = var.tags
}

resource "azurerm_monitor_action_group" "this" {
  name                = "ag-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  short_name          = "cap90"
  tags                = var.tags

  email_receiver {
    name          = "equipe"
    email_address = var.alert_email
  }
}

# ---------- Test de disponibilité (ping de /health toutes les 5 min) ----------
resource "azurerm_application_insights_standard_web_test" "health" {
  name                    = "wt-${var.name_prefix}-health"
  resource_group_name     = var.resource_group_name
  location                = var.location
  application_insights_id = azurerm_application_insights.this.id
  geo_locations           = ["emea-nl-ams-azr", "emea-fr-pra-edge", "emea-gb-db3-azr"]
  frequency               = 300
  timeout                 = 30
  enabled                 = true

  request {
    url = var.health_url
  }

  tags = merge(var.tags, {
    "hidden-link:${azurerm_application_insights.this.id}" = "Resource"
  })

  lifecycle {
    ignore_changes = [tags]
  }
}

# ---------- Alerte 1 : disponibilité ----------
resource "azurerm_monitor_metric_alert" "availability" {
  name                = "alert-${var.name_prefix}-availability"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.this.id]
  description         = "Disponibilité du endpoint /health inférieure à 90 %"
  severity            = 1
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = var.tags

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "availabilityResults/availabilityPercentage"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 90
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# ---------- Alerte 2 : requêtes en échec (erreurs HTTP) ----------
resource "azurerm_monitor_metric_alert" "failed_requests" {
  name                = "alert-${var.name_prefix}-http-errors"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.this.id]
  description         = "Plus de 5 requêtes en échec en 5 minutes"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "requests/failed"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = 5
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# ---------- Alerte 3 : latence ----------
resource "azurerm_monitor_metric_alert" "latency" {
  name                = "alert-${var.name_prefix}-latency"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.this.id]
  description         = "Durée moyenne des requêtes au-dessus du seuil"
  severity            = 3
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = var.tags

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "requests/duration"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = var.latency_threshold_ms
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# ---------- Alerte 4 : budget ----------
resource "azurerm_consumption_budget_resource_group" "this" {
  name              = "budget-${var.name_prefix}"
  resource_group_id = var.resource_group_id
  amount            = var.budget_amount
  time_grain        = "Monthly"

  time_period {
    start_date = var.budget_start_date
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
  }

  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_emails = [var.alert_email]
  }
}

# ---------- Tableau de bord ----------
# Le JSON est dans dashboard.json.tpl. Pour l'enrichir : créer/ajuster le dashboard
# dans le portail, "Télécharger" son JSON, puis remplacer l'ID de la ressource par ${appinsights_id}.
resource "azurerm_portal_dashboard" "this" {
  name                = "dash-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = merge(var.tags, { "hidden-title" = "Cap90 - Supervision" })

  dashboard_properties = templatefile("${path.module}/dashboard.json.tpl", {
    appinsights_id = azurerm_application_insights.this.id
  })
}
