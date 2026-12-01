output "vm_name" {
  value = azurerm_linux_virtual_machine.app.name
}

output "vm_private_ip" {
  value = azurerm_network_interface.vm.private_ip_address
}
