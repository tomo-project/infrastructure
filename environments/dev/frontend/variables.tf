variable "environment" {
  description = "배포 환경 이름입니다."
  type        = string
  default     = "dev"
}

variable "name" {
  description = "프론트엔드 인프라 리소스에 사용할 기본 이름입니다."
  type        = string
  default     = "frontend-dev"

  # 이름이 달라지면 import로 등록한 버킷과 역할을 지우고 다시 만들게 된다.
  validation {
    condition     = var.name == "frontend-dev"
    error_message = "import로 등록한 개발 리소스와 이름이 같아야 하므로 frontend-dev만 사용할 수 있습니다."
  }
}

variable "tags" {
  description = "태그 또는 라벨을 지원하는 프론트엔드 리소스에 적용할 공통 메타데이터입니다."
  type        = map(string)
  default = {
    environment = "dev"
    managed_by  = "terraform"
    service     = "frontend"
  }
}

variable "domain" {
  description = "개발 프론트엔드에 연결할 도메인"
  type        = string
  default     = "dev.tomodoro.kr"
}

variable "certificate_domain" {
  description = "us-east-1에 발급된 ACM 인증서의 대표 도메인"
  type        = string
  default     = "tomodoro.kr"
}

variable "github_oidc_subjects" {
  description = "배포 역할을 사용할 수 있는 GitHub Actions 작업의 OIDC sub 값 목록"
  type        = list(string)
  default = [
    "repo:tomo-project@330337360/frontend@1374142890:environment:development",
  ]
}
