resource "libvirt_volume" "control_plane" {
  name           = "control_plane"
  base_volume_id = libvirt_volume.root_cloudinit_hv1.id
  size           = 21474836480 # 20G (was 10G — control plane ran out of space)
}

data "template_file" "user_data_control" {
  template = file("${path.module}/configs/control_plane/cloud_init.cfg")
  vars = {
    nfs_server_ip = var.nfs_server_ip
    ip_addr = var.control_node_ip
    ip6_addr = var.control_node_ip6
  }
}

data "template_file" "network_config_control" {
  template = file("${path.module}/configs/control_plane/network_config.cfg")
  vars = {
    ip_addr = var.control_node_ip
    ip6_addr = var.control_node_ip6
    node_subnet = var.node_subnet_range
  }
}

resource "libvirt_cloudinit_disk" "control_init" {
  name           = "commoninit.iso"
  user_data      = data.template_file.user_data_control.rendered
  network_config = data.template_file.network_config_control.rendered
  pool           = libvirt_pool.k8s_hv1.name
}

# Create the machine
resource "libvirt_domain" "domain-control" {
  name   = "k8s-control-plane"
  memory = "4096"
  vcpu   = 2

  cloudinit = libvirt_cloudinit_disk.control_init.id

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
    volume_id = libvirt_volume.control_plane.id
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }

  autostart = true
}
