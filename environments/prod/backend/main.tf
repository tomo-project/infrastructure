provider "google" {
  project = var.project_id
  region  = "asia-northeast3"
}

resource "google_project_service" "required" {
  for_each = toset([
    "compute.googleapis.com",
    "iap.googleapis.com",
    "oslogin.googleapis.com",
    "servicenetworking.googleapis.com",
    "sqladmin.googleapis.com",
  ])

  service            = each.value
  disable_on_destroy = false
}

resource "google_compute_network" "backend" {
  name                    = var.name
  auto_create_subnetworks = false

  depends_on = [google_project_service.required]
}

resource "google_compute_subnetwork" "backend" {
  name                     = var.name
  network                  = google_compute_network.backend.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true
}

resource "google_compute_firewall" "web" {
  name          = "${var.name}-web"
  network       = google_compute_network.backend.id
  source_ranges = ["0.0.0.0/0"]
  target_tags   = [var.name]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

resource "google_compute_firewall" "iap_ssh" {
  name          = "${var.name}-iap-ssh"
  network       = google_compute_network.backend.id
  source_ranges = ["35.235.240.0/20"]
  target_tags   = [var.name]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_address" "backend" {
  name = var.name

  depends_on = [google_project_service.required]
}

resource "google_compute_instance" "backend" {
  name         = var.name
  zone         = var.zone
  machine_type = "e2-standard-2"
  tags         = [var.name]
  labels       = merge(var.tags, { environment = var.environment })

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      type  = "pd-balanced"
      size  = 40
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.backend.id

    access_config {
      nat_ip = google_compute_address.backend.address
    }
  }

  metadata = {
    enable-oslogin = "TRUE"
    startup-script = replace(file("${path.module}/startup.sh"), "\r\n", "\n")
  }

  service_account {
    email  = "tomo-backend-vm@${var.project_id}.iam.gserviceaccount.com"
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot = true
  }
}

resource "google_compute_global_address" "private_services" {
  name          = "${var.name}-private-services"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.backend.id
}

resource "google_service_networking_connection" "private_services" {
  network                 = google_compute_network.backend.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services.name]
}

resource "google_sql_database_instance" "mysql" {
  name                = "${var.name}-mysql"
  database_version    = "MYSQL_8_0"
  deletion_protection = true

  settings {
    edition                     = "ENTERPRISE"
    tier                        = "db-f1-micro"
    availability_type           = "ZONAL"
    disk_type                   = "PD_SSD"
    disk_size                   = 10
    deletion_protection_enabled = true
    user_labels                 = merge(var.tags, { environment = var.environment })

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.backend.id
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled = true
    }

    final_backup_config {
      enabled        = true
      retention_days = 30
    }
  }

  depends_on = [google_service_networking_connection.private_services]
}
