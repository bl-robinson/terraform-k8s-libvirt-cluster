locals {
  hv1_workers = {
    k8s-worker-1 = { ip = "10.0.0.21", ip6 = "2a06:61c2:27ae::1:0007", memory = "12288" }
    k8s-worker-2 = { ip = "10.0.0.22", ip6 = "2a06:61c2:27ae::1:0008", memory = "12288" }
  }
}

resource "libvirt_volume" "worker" {
  for_each       = local.hv1_workers
  name           = each.key
  base_volume_id = libvirt_volume.root_cloudinit_hv1.id
  size           = 53687091200 # Size in Bytes (50G)
  pool           = libvirt_pool.k8s_hv1.name
}

data "template_file" "user_data_worker" {
  for_each = local.hv1_workers
  template = file("${path.module}/configs/workers/cloud_init.cfg")
  vars = {
    name          = each.key
    worker_count  = local.total_worker_count
    nfs_server_ip = var.nfs_server_ip
    ip_addr     = each.value.ip
    ip6_addr    = each.value.ip6
  }
}

data "template_file" "network_config_worker" {
  for_each = local.hv1_workers
  template = file("${path.module}/configs/workers/network_config.cfg")
  vars = {
    ip_addr     = each.value.ip
    node_subnet      = var.node_subnet_range
    ip6_addr    = each.value.ip6
  }
}

resource "libvirt_cloudinit_disk" "commoninit-worker" {
  for_each       = local.hv1_workers
  name           = "commoninit-worker-${each.key}.iso"
  user_data      = data.template_file.user_data_worker[each.key].rendered
  network_config = data.template_file.network_config_worker[each.key].rendered
  pool           = libvirt_pool.k8s_hv1.name
}

# Create the machine
resource "libvirt_domain" "domain-debian-worker" {
  for_each = local.hv1_workers
  name     = each.key
  memory   = each.value.memory
  vcpu     = 7

  cloudinit = libvirt_cloudinit_disk.commoninit-worker[each.key].id

  network_interface {
    macvtap = "enp2s0"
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
    volume_id = libvirt_volume.worker[each.key].id
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
  autostart = true
}
