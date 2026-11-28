output "log_analytics_workspace_id" {
  value = azurerm_log_analytics_workspace.this.id
}

output "app_insights_id" {
  value = azurerm_application_insights.this.id
}

output "app_insights_connection_string" {
  description = "Valeur de APPLICATIONINSIGHTS_CONNECTION_STRING"
  value       = azurerm_application_insights.this.connection_string
  sensitive   = true
}

output "action_group_id" {
  value = azurerm_monitor_action_group.this.id
}
