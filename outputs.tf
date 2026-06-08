output "vm_name" {
  description = "Имя созданной виртуальной машины"
  value       = libvirt_domain.vm.name
}

output "vm_ip_address" {
  description = "IP-адрес виртуальной машины"
  value       = libvirt_domain.vm.network_interface[0].addresses[0]
}
