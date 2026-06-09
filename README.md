# Домашнее задание: Terraform — автоматизация создания виртуальной машины




## Цель

Освоить базовую автоматизацию развёртывания виртуальной машины с помощью Terraform, используя подход Infrastructure as Code (IaC).

**Задачи:**
- Написать Terraform-скрипт для создания ВМ
- Получить навыки работы с провайдерами, ресурсами и outputs
- Понять принципы декларативного управления инфраструктурой
## Архитектура
![Архитектура проекта](screenshots/Architecture.svg)
---

## Окружение

| Компонент | Описание |
|-----------|----------|
| **Хост-система** | Windows 11 Pro с WSL2 (Ubuntu 22.04) |
| **Процессор** | Intel Core i7 |
| **ОЗУ** | 128 ГБ |
| **Диск** | 4 ТБ NVMe |
| **Гипервизор** | KVM/libvirt внутри WSL2 |
| **Terraform** | v1.12.2 |
| **Провайдер** | dmacvicar/libvirt v0.7.1 |
| **Образ ВМ** | Ubuntu 22.04 Server Cloud Image |

---

## Структура проекта
terraform-libvirt/
├── main.tf # Основная конфигурация инфраструктуры
├── outputs.tf # Выходные параметры (IP-адрес, имя ВМ)
├── cloud-init.yaml # Настройки cloud-init для первичной инициализации
├── .terraformrc # Конфигурация зеркала провайдеров
├── .gitignore # Игнорируемые файлы Git
├── screenshots/ # Скриншоты выполнения
└── README.md # Документация проекта

text

---

## Пошаговое выполнение

### Шаг 1. Подготовка окружения

Установка KVM и libvirt в WSL2:

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y qemu-kvm libvirt-daemon-system libvirt-clients bridge-utils virtinst virt-manager cpu-checker
Добавление пользователя в группы и запуск сервиса:

bash
sudo usermod -aG libvirt $USER
sudo usermod -aG kvm $USER
sudo systemctl enable libvirtd
sudo systemctl start libvirtd
Проверка поддержки аппаратной виртуализации:

bash
egrep -c '(vmx|svm)' /proc/cpuinfo   # Вывод: 40
kvm-ok                                # INFO: /dev/kvm exists
virsh list --all                      # Пустой список (ошибок нет)
~/terraform-libvirt/screenshots/01-kvm-ok.png

Шаг 2. Установка Terraform
Terraform v1.12.2 установлен вручную из официального архива, так как официальный репозиторий HashiCorp был недоступен.

bash
wget https://releases.hashicorp.com/terraform/1.12.2/terraform_1.12.2_linux_amd64.zip
unzip terraform_1.12.2_linux_amd64.zip
sudo mv terraform /usr/local/bin/
terraform --version
~/terraform-libvirt/screenshots/02-terraform-version.png

Шаг 3. Написание конфигурации Terraform
main.tf — основной файл с описанием инфраструктуры
hcl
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

resource "libvirt_pool" "default" {
  name = "default"
  type = "dir"
  path = "/var/lib/libvirt/images"
}

resource "libvirt_volume" "ubuntu_image" {
  name   = "ubuntu-22.04-server-cloudimg-amd64.img"
  source = "https://cloud-images.ubuntu.com/releases/22.04/release/ubuntu-22.04-server-cloudimg-amd64.img"
  pool   = libvirt_pool.default.name
  format = "qcow2"
}

resource "libvirt_volume" "vm_disk" {
  name           = "terraform-vm-disk.qcow2"
  base_volume_id = libvirt_volume.ubuntu_image.id
  pool           = libvirt_pool.default.name
  size           = 10737418240
}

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
outputs.tf — выходные параметры
hcl
output "vm_ip_address" {
  description = "IP-адрес созданной виртуальной машины"
  value       = libvirt_domain.vm.network_interface[0].addresses[0]
}

output "vm_name" {
  description = "Имя виртуальной машины"
  value       = libvirt_domain.vm.name
}
cloud-init.yaml — настройка ВМ при первом запуске
yaml
#cloud-config
hostname: terraform-vm
users:
  - name: ubuntu
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    lock_passwd: false
    ssh_authorized_keys:
      - ${ssh_key}
ssh_pwauth: false
disable_root: true
~/terraform-libvirt/screenshots/03-project-files.png

Шаг 4. Настройка зеркала провайдеров
Из-за сетевых ограничений реестр HashiCorp был недоступен напрямую. Настроено зеркало Яндекса:

hcl
# ~/.terraformrc
provider_installation {
  network_mirror {
    url = "https://terraform-mirror.yandexcloud.net/"
    include = ["registry.terraform.io/*/*"]
  }
  direct {
    exclude = ["registry.terraform.io/*/*"]
  }
}
Шаг 5. Инициализация Terraform
bash
terraform init
Вывод:

text
Initializing the backend...
Initializing provider plugins...
- Finding dmacvicar/libvirt versions matching "0.7.1"...
- Finding latest version of hashicorp/template...
- Installing dmacvicar/libvirt v0.7.1...
- Installing hashicorp/template v2.2.0...
Terraform has been successfully initialized!
~/terraform-libvirt/screenshots/04-terraform-init.png

Шаг 6. Проверка плана выполнения
bash
terraform plan
План показал создание 5 ресурсов:

libvirt_pool.default — пул хранения

libvirt_volume.ubuntu_image — скачивание образа Ubuntu (~500 МБ)

libvirt_volume.vm_disk — диск ВМ (10 ГБ)

libvirt_cloudinit_disk.vm_init — конфигурация cloud-init с SSH-ключом

libvirt_domain.vm — виртуальная машина (2 vCPU, 2 ГБ RAM)

~/terraform-libvirt/screenshots/05-terraform-plan.png

Шаг 7. Создание инфраструктуры
bash
terraform apply -auto-approve
Результат выполнения:

text
Apply complete! Resources: 5 added, 0 changed, 0 destroyed.

Outputs:

vm_ip_address = "192.168.122.178"
vm_name = "terraform-homework-vm"
~/terraform-libvirt/screenshots/06-terraform-apply.png

Шаг 8. Проверка результата
Проверка через virsh:
bash
virsh list --all
# Id   Name                     State
# 12   terraform-homework-vm    running

virsh net-dhcp-leases default
# 192.168.122.178/24   terraform-homework-vm
Подключение по SSH:
bash
ssh ubuntu@192.168.122.178
text
Welcome to Ubuntu 22.04.5 LTS (GNU/Linux 5.15.0-179-generic x86_64)
ubuntu@terraform-vm:~$
~/terraform-libvirt/screenshots/07-ssh-connection.png

Проверка внутри ВМ:
bash
hostname    # terraform-vm
whoami      # ubuntu
df -h /     # /dev/vda1   9.5G  1.6G  7.4G  18% /
ip a        # ens3: 192.168.122.178/24
~/terraform-libvirt/screenshots/08-inside-vm.png

Возникшие сложности и их решение
№	Проблема	Причина	Решение
1	wget репозитория HashiCorp возвращает 404	Изменение URL или сетевое ограничение	Скачал Terraform вручную через браузер с VPN
2	snap install terraform выдаёт внутреннюю ошибку	Некорректная установка snap-пакета	Удалил snap-версию. Установил из архива в /usr/local/bin
3	terraform init не может подключиться к registry.terraform.io	Сетевые ограничения в WSL2	Настроил зеркало Яндекса в ~/.terraformrc
4	Ошибки синтаксиса при использовании libvirt v0.9.8	Версия провайдера имеет другой синтаксис API	Зафиксировал версию 0.7.1, совместимую с конфигурацией
5	mkisofs: executable file not found при создании cloud-init ISO	Отсутствует пакет genisoimage	Установил: sudo apt install -y genisoimage
6	ВМ получила адрес 192.168.122.178 (другая подсеть)	Это стандартная NAT-сеть libvirt, изолированная внутри WSL2	ВМ полностью доступна с хоста WSL2 по этому адресу
Выводы
В ходе выполнения домашнего задания:

Освоен Terraform — получены практические навыки написания конфигураций на HCL, работы с провайдерами, ресурсами, data-источниками и outputs.

Поняты принципы IaC — инфраструктура описана в виде декларативного кода, который можно хранить в Git, версионировать и воспроизводить многократно. Любой разработчик может повторить окружение одной командой.

Создана работающая ВМ — виртуальная машина с Ubuntu 22.04 (2 vCPU, 2 ГБ RAM, 10 ГБ диск) успешно развёрнута локально через KVM/libvirt. Получен IP-адрес, выполнено успешное SSH-подключение.

Получен опыт решения проблем — сетевые ограничения, несовместимость версий провайдеров, отсутствие системных зависимостей — все проблемы диагностированы и устранены, решения задокументированы.

Ключевой результат: Terraform позволяет автоматизировать создание инфраструктуры, исключая ручные операции и связанные с ними ошибки. Инфраструктура становится воспроизводимой, документированной и управляемой через код.

Инструкция по воспроизведению
Требования
WSL2 с Ubuntu

KVM/libvirt

Terraform v1.12.2+

Запуск
bash
# 1. Клонировать репозиторий
git clone <url-репозитория>
cd terraform-libvirt

# 2. Проверить наличие SSH-ключа
ls ~/.ssh/id_rsa.pub

# 3. Инициализировать Terraform
terraform init

# 4. Проверить план
terraform plan

# 5. Создать инфраструктуру
terraform apply -auto-approve

# 6. Подключиться к ВМ
ssh ubuntu@$(terraform output -raw vm_ip_address)

# 7. Удалить ресурсы после использования
terraform destroy -auto-approve
Очистка ресурсов
bash
terraform destroy -auto-approve
Результат:

text
Destroy complete! Resources: 5 destroyed.
~/terraform-libvirt/screenshots/09-terraform-destroy.png
