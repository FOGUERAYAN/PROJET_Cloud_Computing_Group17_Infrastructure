output "vm_name" {
  value = azurerm_linux_virtual_machine.app.name
}

output "vm_private_ip" {
  value = azurerm_network_interface.vm.private_ip_address
}

output "function_app_name" {
  description = "Nom de la Function app (variable FUNCTION_APP_NAME de la CI)"
  value       = azurerm_function_app_flex_consumption.func.name
}

output "function_principal_id" {
  description = "principal_id de l'identité de la Function (rôles data sur le stockage de l'app)"
  value       = azurerm_user_assigned_identity.func.principal_id
}
