provider "google" {
  project = var.project_id
  region  = "asia-northeast3"
}

locals {
  backend_vm_service_account_email = "tomo-backend-vm@${var.project_id}.iam.gserviceaccount.com"
}

resource "google_project_service" "required" {
  for_each = toset([
    "compute.googleapis.com",
    "iap.googleapis.com",
    "iamcredentials.googleapis.com",
    "logging.googleapis.com",
    "oslogin.googleapis.com",
    "servicenetworking.googleapis.com",
    "sqladmin.googleapis.com",
    "storage.googleapis.com",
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
    email  = local.backend_vm_service_account_email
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
  database_version    = "MYSQL_8_4"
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
      enabled  = true
      location = "asia-northeast3"
    }

    final_backup_config {
      enabled        = true
      retention_days = 30
    }

    database_flags {
      name  = "cloudsql_mysql_audit"
      value = "ON"
    }
  }

  depends_on = [google_service_networking_connection.private_services]
}

resource "google_project_iam_audit_config" "cloudsql_audit" {
  project = var.project_id
  service = "cloudsql.googleapis.com"

  audit_log_config {
    log_type = "ADMIN_READ"
  }

  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }

  depends_on = [google_project_service.required]
}

resource "google_storage_bucket" "profile_images" {
  name                        = "${var.project_id}-${var.name}-profile-images"
  project                     = var.project_id
  location                    = "ASIA-NORTHEAST3"
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  labels                      = merge(var.tags, { environment = var.environment })

  versioning {
    enabled = false
  }

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  depends_on = [google_project_service.required]
}

resource "google_storage_bucket_iam_member" "profile_images_vm" {
  bucket = google_storage_bucket.profile_images.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${local.backend_vm_service_account_email}"
}

resource "google_project_iam_custom_role" "profile_image_signer" {
  project     = var.project_id
  role_id     = "terraformBackendProfileImageSigner"
  title       = "Backend Profile Image Signer"
  permissions = ["iam.serviceAccounts.signBlob"]
}

resource "google_service_account_iam_member" "profile_image_signer" {
  service_account_id = "projects/${var.project_id}/serviceAccounts/${local.backend_vm_service_account_email}"
  role               = google_project_iam_custom_role.profile_image_signer.name
  member             = "serviceAccount:${local.backend_vm_service_account_email}"
}

resource "google_project_iam_audit_config" "storage_audit" {
  project = var.project_id
  service = "storage.googleapis.com"

  audit_log_config {
    log_type = "ADMIN_READ"
  }

  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }

  depends_on = [google_project_service.required]
}

resource "google_logging_project_bucket_config" "audit_logs" {
  project         = var.project_id
  location        = "asia-northeast3"
  bucket_id       = "${var.name}-audit-logs"
  retention_days  = 400
  deletion_policy = "ABANDON"
  description     = "Cloud SQL MySQL 감사 로그 보관 버킷 (서울 리전, 400일)"

  depends_on = [google_project_service.required]
}

locals {
  mysql_audit_log_filter = <<-EOT
    resource.type="cloudsql_database"
    logName="projects/${var.project_id}/logs/cloudaudit.googleapis.com%2Fdata_access"
    protoPayload.serviceName="cloudsql.googleapis.com"
    protoPayload.request.@type="type.googleapis.com/google.cloud.sql.audit.v1.MysqlAuditEntry"
  EOT

  gcs_audit_log_filter = <<-EOT
    resource.type="gcs_bucket"
    logName="projects/${var.project_id}/logs/cloudaudit.googleapis.com%2Fdata_access"
    protoPayload.serviceName="storage.googleapis.com"
    resource.labels.bucket_name="${google_storage_bucket.profile_images.name}"
  EOT
}

resource "google_logging_project_sink" "audit_logs" {
  name                   = "${var.name}-audit-logs"
  project                = var.project_id
  destination            = "logging.googleapis.com/projects/${var.project_id}/locations/asia-northeast3/buckets/${google_logging_project_bucket_config.audit_logs.bucket_id}"
  filter                 = local.mysql_audit_log_filter
  unique_writer_identity = true
}

resource "google_logging_project_sink" "gcs_audit_logs" {
  name                   = "${var.name}-gcs-audit-logs"
  project                = var.project_id
  destination            = "logging.googleapis.com/projects/${var.project_id}/locations/asia-northeast3/buckets/${google_logging_project_bucket_config.audit_logs.bucket_id}"
  filter                 = local.gcs_audit_log_filter
  unique_writer_identity = true

  exclusions {
    name        = "exclude-successful-profile-image-reads"
    description = "화면 표시용으로 표시된 성공한 프로필 이미지 조회 제외"
    filter      = <<-EOT
      protoPayload.methodName="storage.objects.get"
      AND (NOT protoPayload.status.code:* OR protoPayload.status.code=0)
      AND protoPayload.metadata.audit_context.audit_info."x-goog-custom-audit-purpose"="profile-image-display"
    EOT
  }
}

resource "google_logging_project_sink" "default" {
  name        = "_Default"
  project     = var.project_id
  destination = "logging.googleapis.com/projects/${var.project_id}/locations/global/buckets/_Default"
  filter      = "NOT LOG_ID(\"cloudaudit.googleapis.com/activity\") AND NOT LOG_ID(\"externalaudit.googleapis.com/activity\") AND NOT LOG_ID(\"cloudaudit.googleapis.com/system_event\") AND NOT LOG_ID(\"externalaudit.googleapis.com/system_event\") AND NOT LOG_ID(\"cloudaudit.googleapis.com/access_transparency\") AND NOT LOG_ID(\"externalaudit.googleapis.com/access_transparency\")"

  exclusions {
    name        = "exclude-${var.name}-mysql-audit-logs"
    description = "서울 리전 전용 버킷(${var.name}-audit-logs)에 저장되는 Cloud SQL MySQL 감사 로그 중복 저장 제외"
    filter      = local.mysql_audit_log_filter
  }

  exclusions {
    name        = "exclude-${var.name}-gcs-audit-logs"
    description = "GCS 프로필 이미지 버킷 감사 로그는 전용 싱크에서 처리"
    filter      = local.gcs_audit_log_filter
  }

  depends_on = [
    google_logging_project_sink.audit_logs,
    google_logging_project_sink.gcs_audit_logs,
  ]
}
