# Module compute : VM Linux sans IP publique, derrière le Load Balancer.
# Elle lance l'image Cap90 depuis l'ACR avec l'identité de l'app (cloud-init).

# Clé SSH générée par Terraform (aucun port 22 ouvert : accès d'urgence par la console série Azure)
resource "tls_private_key" "vm" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "azurerm_network_interface" "vm" {
  name                = "nic-vm-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_app_id
    private_ip_address_allocation = "Dynamic"
  }
}

# La carte réseau rejoint le pool du Load Balancer
resource "azurerm_network_interface_backend_address_pool_association" "vm" {
  network_interface_id    = azurerm_network_interface.vm.id
  ip_configuration_name   = "internal"
  backend_address_pool_id = var.lb_backend_pool_id
}

resource "azurerm_linux_virtual_machine" "app" {
  name                  = "vm-${var.name_suffix}"
  location              = var.location
  resource_group_name   = var.resource_group_name
  size                  = var.vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.vm.id]
  disk_controller_type  = "NVMe"
  tags                  = var.tags

  # Script de démarrage : Docker + Azure CLI, lecture du secret, connexion ACR, lancement de cap90
  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml", {
    app_port             = var.app_port
    client_id            = var.app_identity_client_id
    acr_name             = var.acr_name
    app_image            = var.app_image
    key_vault_name       = var.key_vault_name
    storage_account_name = var.storage_account_name
  }))

  # VM Spot : Azure for Students a un quota de 0 vCPU sur la famille Falsv7
  # (demande d'augmentation refusée), mais 3 vCPU de quota "low-priority" utilisables en Spot.
  # Deallocate : en cas d'éviction la VM est éteinte, pas supprimée (on la redémarre).
  # max_bid_price = -1 : on paie au plus le prix normal, pas d'éviction pour cause de prix.
  priority        = "Spot"
  eviction_policy = "Deallocate"
  max_bid_price   = -1

  admin_ssh_key {
    username   = var.admin_username
    public_key = tls_private_key.vm.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  # Ubuntu 24.04 LTS Gen2 (obligatoire pour la série v7)
  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # Identité user-assigned de l'app (module security de Maroua) : AcrPull, Key Vault Secrets User, rôles Storage
  identity {
    type         = "UserAssigned"
    identity_ids = [var.app_identity_id]
  }

  # Diagnostics de démarrage (stockage géré par Azure) : permet la console série
  boot_diagnostics {}
}
