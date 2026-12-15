variable "hypervisor2_ip" {
  type = string
}

provider "libvirt" {
  alias = "hv2"
  uri   = "qemu+ssh://benr@${var.hypervisor2_ip}/system?sshauth=privkey&keyfile=${var.ssh_keyfile_path}"
}

resource "libvirt_pool" "k8s_hv2" {
  provider = libvirt.hv2
  name     = "k8s"
  type     = "dir"
  path     = "/var/lib/k8s-pool"
}

resource "libvirt_volume" "root_cloudinit_hv2" {
  provider = libvirt.hv2
  name     = "debian-qcow2"
  source   = local.debian_image_source
}

locals {
  hv2_workers = {
    k8s-worker-3 = { ip = "10.0.0.23", ip6 = "2a06:61c2:27ae::1:0009", memory = "7168" }
    k8s-worker-4 = { ip = "10.0.0.24", ip6 = "2a06:61c2:27ae::1:000A", memory = "7168" }
  }
}

resource "libvirt_volume" "worker_hv2" {
  for_each       = local.hv2_workers
  provider       = libvirt.hv2
  pool           = libvirt_pool.k8s_hv2.name
  name           = each.key
  base_volume_id = libvirt_volume.root_cloudinit_hv2.id
  size           = 53687091200 # Size in Bytes (50G)
}

data "template_file" "user_data_worker_hv2" {
  for_each = local.hv2_workers
  template = file("${path.module}/configs/workers/cloud_init.cfg")
  vars = {
    name          = each.key
    worker_count  = local.total_worker_count
    nfs_server_ip = var.nfs_server_ip
    ip_addr     = each.value.ip
    ip6_addr    = each.value.ip6
  }
}

data "template_file" "network_config_worker_hv2" {
  for_each = local.hv2_workers
  template = file("${path.module}/configs/workers/network_config.cfg")
  vars = {
    ip_addr     = each.value.ip
    node_subnet      = var.node_subnet_range
    ip6_addr    = each.value.ip6
  }
}

resource "libvirt_cloudinit_disk" "commoninit-worker_hv2" {
  for_each       = local.hv2_workers
  provider       = libvirt.hv2
  name           = "commoninit-worker-${each.key}.iso"
  user_data      = data.template_file.user_data_worker_hv2[each.key].rendered
  network_config = data.template_file.network_config_worker_hv2[each.key].rendered
  pool           = libvirt_pool.k8s_hv2.name
}

# Create the machine
resource "libvirt_domain" "domain-debian-worker_hv2" {
  for_each = local.hv2_workers
  provider = libvirt.hv2
  name     = each.key
  memory   = each.value.memory
  vcpu     = 2

  cloudinit = libvirt_cloudinit_disk.commoninit-worker_hv2[each.key].id

  network_interface {
    macvtap = "enx00e04c6806c5"
  }

  # Lets IPv6 neighbour discovery through macvtap, see the file for why
  xml {
    xslt = file("${path.module}/configs/trust_guest_rx_filters.xsl")
  }

  cpu {
    mode = "host-passthrough"
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }

  console {
    type        = "pty"
    target_type = "virtio"
    target_port = "1"
  }

  disk {
    volume_id = libvirt_volume.worker_hv2[each.key].id
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
  autostart = true
}
