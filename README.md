# Infrastructure

Terraform으로 개발·운영 인프라를 관리하며, 운영 백엔드는 GCP 서울 리전에 구성합니다.

## 제공 항목

- 개발 및 운영 환경의 프론트엔드·백엔드별 Terraform root module
- 서비스별 변수와 `terraform.tfvars.example`
- Terraform 포맷 및 검증을 위한 GitHub Actions workflow
- 재사용 모듈을 추가하기 위한 `modules/`
- Issue, Pull Request, Commit 및 Branch 협업 문서

## 구조

```text
.
├── .github/
│   └── workflows/
│       └── terraform-check.yml
├── environments/
│   ├── dev/
│   │   ├── frontend/
│   │   └── backend/
│   └── prod/
│       ├── frontend/
│       └── backend/
├── modules/
├── docs/
├── scripts/
├── .gitignore
├── README.md
└── versions.tf
```

각 `environments/{환경}/{서비스}` 디렉터리를 독립적인 Terraform 루트 모듈로 관리하며, 초기화와 변경 계획 확인은 모듈별로 진행합니다.

## 로컬 검증

저장소 루트에서 다음 명령을 실행합니다.

```powershell
terraform fmt -check -recursive

terraform -chdir=environments/dev/frontend init -backend=false
terraform -chdir=environments/dev/frontend validate

terraform -chdir=environments/dev/backend init -backend=false
terraform -chdir=environments/dev/backend validate

terraform -chdir=environments/prod/frontend init -backend=false
terraform -chdir=environments/prod/frontend validate

terraform -chdir=environments/prod/backend init -backend=false
terraform -chdir=environments/prod/backend validate
```

## 환경 변수 적용

예시 파일을 복사한 뒤 환경에 맞는 값을 입력합니다.

```powershell
Copy-Item environments/dev/frontend/terraform.tfvars.example environments/dev/frontend/terraform.tfvars
Copy-Item environments/dev/backend/terraform.tfvars.example environments/dev/backend/terraform.tfvars
Copy-Item environments/prod/frontend/terraform.tfvars.example environments/prod/frontend/terraform.tfvars
Copy-Item environments/prod/backend/terraform.tfvars.example environments/prod/backend/terraform.tfvars
```

`terraform.tfvars`, Terraform state 파일, 인증 정보는 저장소에 커밋하지 않습니다.

## GCP 운영 백엔드

| 항목 | 구성 |
| --- | --- |
| 리전 | 서울 (`asia-northeast3`) |
| 백엔드 VM | Compute Engine `e2-standard-2` 1대, Balanced PD 40 GiB |
| 네트워크 | 운영 전용 VPC, VM용 고정 공인 IPv4 1개 |
| 데이터베이스 | Cloud SQL for MySQL 8.4 `db-f1-micro`, SSD 10 GiB, 사설 IP, TLS 필수, 삭제 보호 및 최종 백업, 감사 플러그인(`cloudsql_mysql_audit=ON`) |
| 프로필 이미지 저장소 | GCS 버킷(`asia-northeast3`, `STANDARD`), 균일한 버킷 수준 액세스, 공개 액세스 차단, `tomo-backend-vm`에 버킷 범위 `Storage Object User` 권한, 버전 관리 및 Soft Delete 비활성화, `force_destroy=false` |
| 감사 로그 | Cloud Logging 버킷(서울 리전 `asia-northeast3`, 400일 보관), Cloud SQL·GCS Data Access 감사 로그 수집 및 싱크 연결(`_Default` 중복 저장 제외) |

### 생성

- 결제가 연결된 GCP 프로젝트 준비 후 저장소 루트에서 실행
- 운영 state는 HCP Terraform의 `tomo-project/tomo-prod-backend`에 저장
- 리소스 이름과 공통 라벨의 기본값은 `terraform.tfvars.example`과 동일하며 로컬과 Actions에서 공통으로 사용
- VM 전용 서비스 계정 `tomo-backend-vm`에는 프로젝트 IAM 역할을 부여하지 않고, 운영 적용 계정에는 해당 계정 연결 권한만 부여
- 워크스페이스는 Local 실행 모드로 두고, GitHub Actions에서 실행할 때는 `TF_TOKEN_app_terraform_io`를 시크릿으로 주입

```powershell
gcloud auth application-default login
terraform login
Copy-Item environments/prod/backend/terraform.tfvars.example environments/prod/backend/terraform.tfvars
# terraform.tfvars의 project_id를 운영 프로젝트 ID로 수정합니다.
terraform -chdir=environments/prod/backend init
terraform -chdir=environments/prod/backend plan
```

- 생성 대상 확인 후 `terraform -chdir=environments/prod/backend apply` 실행
- 백엔드 저장소의 배포에 사용할 출력값은 `backend_public_ip`, `mysql_private_ip`, `profile_images_bucket_name`
- VM SSH 접속에 필요한 권한은 IAP 및 OS Login

### VM 초기 설정

- VM 부팅 시 시작 스크립트가 Docker 설치용 systemd 서비스를 등록하고, 설치에 실패하면 재부팅 없이 60초 간격으로 재시도
- 백엔드 저장소에서 Java 21 런타임이 포함된 Spring Boot 이미지와 Nginx·Redis·RabbitMQ Compose 구성 배포
- IAP로 VM에 접속한 뒤 `sudo docker compose version`과 `sudo systemctl is-active docker`로 설치 확인
- 설치와 재시도 로그 확인 명령은 `sudo journalctl -u tomo-docker-bootstrap.service -b`

### 백엔드 배포 인계

| 항목 | 배포와 운영에서 확인할 내용 |
| --- | --- |
| Compose 배포 및 롤백 | 백엔드 저장소에서 서비스 이미지와 Nginx 설정을 배포하고, 실패 시 이전 이미지 버전으로 복구 |
| HTTPS 및 외부 접근 | 운영 도메인에서 HTTPS 접속 확인, Redis·RabbitMQ 포트는 Compose 내부에서만 사용 |
| Cloud SQL 및 Flyway | VM에서 사설 IP로 TLS 연결을 확인하고, 애플리케이션은 서버 CA를 검증하도록 설정한 뒤 Flyway 실행 확인 |
| 앱 비밀값 | 백엔드 배포 시 비밀 저장소에서 주입하고, 이미지·Git·Terraform state에 기록하지 않도록 관리 |
| 컨테이너 및 DB 복구 | Redis·RabbitMQ 영속 볼륨과 백업을 설정하고, 컨테이너 재시작 후 데이터 유지와 Cloud SQL 백업 복원을 검증 |
| DB 연결 풀 | 운영 HikariCP 최대 풀 5, 최소 유휴 1, 연결 타임아웃 5초를 초기값으로 적용 |
| 모니터링 및 비용 | VM·Cloud SQL 사용량과 백업 상태를 확인하고, 결제 계정에서 월 목표 예산 95달러 알림을 별도로 구성 |

### 삭제

운영 DB를 폐기할 때만 코드 리뷰를 거쳐 Terraform과 GCP의 삭제 보호를 모두 해제하고, 최종 백업을 켠 상태로 이 변경을 먼저 적용합니다.

- 운영 DB 보호 설정은 `deletion_protection`과 `settings.deletion_protection_enabled`
- 삭제 워크플로는 보호 설정이 남아 있거나 최종 백업이 꺼져 있으면 리소스 삭제 전에 중단
- Cloud SQL 최종 백업 보존 기간은 30일이며, 삭제 후에도 보존 기간 동안 백업 저장 비용 발생 가능
- 감사 로그 버킷(`backend-prod-audit-logs`)은 `deletion_policy = "ABANDON"`으로 설정해 삭제 시 Terraform state에서만 분리되고 GCP에 유지되며, 추후 같은 이름으로 다시 관리할 때 `import` 필요
- VM 부팅 디스크에서 보존할 데이터는 삭제 전 별도 백업

```powershell
terraform -chdir=environments/prod/backend plan -destroy -out=destroy.tfplan
terraform -chdir=environments/prod/backend apply destroy.tfplan
```

- Cloud SQL 삭제 후 Google Cloud 내부 리소스 보존으로 사설 서비스 연결과 VPC 삭제가 최대 4일 지연될 수 있음
- `Producer services ... are still using this connection` 오류가 나오면 운영 state를 유지하고 보존 기간이 지난 뒤 새 삭제 계획을 생성해 적용

[Google Cloud의 Private Services Access 삭제 안내](https://docs.cloud.google.com/vpc/docs/configure-private-services-access)

## GitHub Actions

[Terraform Check](.github/workflows/terraform-check.yml)는 다음 작업을 자동으로 수행합니다.

- 전체 Terraform 파일 포맷 검사
- `dev/frontend` 환경 초기화 및 검증
- `dev/backend` 환경 초기화 및 검증
- `prod/frontend` 환경 초기화 및 검증
- `prod/backend` 환경 초기화 및 검증

### 운영 백엔드 워크플로

GitHub Actions에서 `main` 브랜치를 선택하고 작업에 맞는 워크플로를 수동으로 실행합니다.

| 워크플로 | 입력 | 동작 |
| --- | --- | --- |
| 운영 백엔드 Terraform 계획 | 없음 | 운영 state를 기준으로 변경 대상 조회 |
| 운영 백엔드 Terraform 적용 | `APPLY backend-prod` | 생성·수정 계획을 적용하고 삭제·교체가 포함된 계획은 중단 |
| 운영 백엔드 Terraform 삭제 | `DESTROY backend-prod` | 운영 state를 기준으로 삭제 계획을 생성해 적용 |

- GitHub Environment는 `backend-prod`
- HCP Terraform 토큰은 Environment secret `TF_TOKEN_APP_TERRAFORM_IO`에 등록
- GCP는 Workload Identity Federation으로 인증하고 적용과 삭제는 각각 전용 서비스 계정으로 실행
- 삭제 전 VM과 Cloud SQL의 필요한 데이터를 백업하고, Cloud SQL 보존 기간으로 사설 연결과 VPC 삭제가 지연되면 기간이 지난 뒤 삭제 워크플로 재실행

## 문서

프로젝트 협업 정책은 `docs/`에서 확인할 수 있습니다.

- [Convention](docs/CONVENTION.md)
- [Workflow](docs/WORKFLOW.md)
- [Labels](docs/LABELS.md)

## 다음 단계

1. 나머지 환경에 필요한 Terraform 공급자와 리소스 구성
2. GitHub Actions에서 Terraform을 실행할 때 사용할 원격 state 저장소 결정
3. 클라우드 리소스별 모듈 추가
4. `plan` 및 `apply` 권한과 배포 workflow 분리
