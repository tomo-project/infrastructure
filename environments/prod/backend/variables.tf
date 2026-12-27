variable "environment" {
  description = "배포 환경 이름입니다."
  type        = string
  default     = "prod"
}

variable "name" {
  description = "백엔드 인프라 리소스에 사용할 기본 이름입니다."
  type        = string
  default     = "backend-prod"
}

variable "tags" {
  description = "태그 또는 라벨을 지원하는 백엔드 리소스에 적용할 공통 메타데이터입니다."
  type        = map(string)
  default = {
    environment = "prod"
    managed_by  = "terraform"
    service     = "backend"
  }
}

variable "project_id" {
  description = "운영 백엔드 리소스를 생성할 GCP 프로젝트 ID"
  type        = string
}

variable "zone" {
  description = "서울 리전에서 Compute Engine VM을 생성할 영역"
  type        = string
  default     = "asia-northeast3-a"

  validation {
    condition     = can(regex("^asia-northeast3-[a-z]$", var.zone))
    error_message = "서울 리전(asia-northeast3)의 영역을 지정해야 합니다."
  }
}

variable "subnet_cidr" {
  description = "운영 백엔드 서브넷에 할당할 IPv4 CIDR 범위"
  type        = string
  default     = "10.30.0.0/24"
}
