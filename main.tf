terraform {
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.7.1"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

# Хранилище для образов и дисков
resource "libvirt_pool" "default" {
  name = "default"
  type = "dir"
  path = "/var/lib/libvirt/images"
}

# Скачиваем облачный образ Ubuntu 22.04
resource "libvirt_volume" "ubuntu_image" {
  name   = "ubuntu-22.04-server-cloudimg-amd64.img"
  source = "https://cloud-images.ubuntu.com/releases/22.04/release/ubuntu-22.04-server-cloudimg-amd64.img"
  pool   = libvirt_pool.default.name
  format = "qcow2"
}

# Корневой диск для ВМ на основе образа
resource "libvirt_volume" "vm_disk" {
  name           = "terraform-vm-disk.qcow2"
  base_volume_id = libvirt_volume.ubuntu_image.id
  pool           = libvirt_pool.default.name
  size           = 10737418240
}

# Cloud-init конфигурация
resource "libvirt_cloudinit_disk" "vm_init" {
  name      = "terraform-vm-init.iso"
  pool      = libvirt_pool.default.name
  user_data = data.template_file.user_data.rendered
}

data "template_file" "user_data" {
  template = file("${path.module}/cloud-init.yaml")
  vars = {
    ssh_key = file("~/.ssh/id_rsa.pub")
  }
}

# Виртуальная машина
resource "libvirt_domain" "vm" {
  name   = "terraform-homework-vm"
  memory = 2048
  vcpu   = 2

  cloudinit = libvirt_cloudinit_disk.vm_init.id

  network_interface {
    network_name   = "default"
    wait_for_lease = true
  }

  disk {
    volume_id = libvirt_volume.vm_disk.id
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
}
