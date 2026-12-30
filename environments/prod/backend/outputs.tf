output "backend_public_ip" {
  description = "Nginx에 접속할 때 사용하는 백엔드 VM의 고정 공인 IPv4 주소"
  value       = google_compute_address.backend.address
}

output "mysql_private_ip" {
  description = "백엔드에서 Cloud SQL MySQL에 연결할 때 사용하는 사설 IPv4 주소"
  value       = google_sql_database_instance.mysql.private_ip_address
}

output "profile_images_bucket_name" {
  description = "운영 백엔드 프로필 이미지를 저장할 GCS 버킷 이름"
  value       = google_storage_bucket.profile_images.name
}
