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
| 데이터베이스 | Cloud SQL for MySQL `db-f1-micro`, SSD 10 GiB, 사설 IP |

### 생성

- 결제가 연결된 GCP 프로젝트 준비 후 저장소 루트에서 실행
- 운영 state는 HCP Terraform의 `tomo-project/tomo-prod-backend`에 저장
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
- 백엔드 저장소의 배포에 사용할 출력값은 `backend_public_ip`와 `mysql_private_ip`
- VM SSH 접속에 필요한 권한은 IAP 및 OS Login

### VM 초기 설정

- VM 첫 부팅 시 시작 스크립트로 Docker Engine과 Compose 플러그인을 설치하고 Docker 서비스를 활성화
- 백엔드 저장소에서 Java 21 런타임이 포함된 Spring Boot 이미지와 Nginx·Redis·RabbitMQ Compose 구성 배포
- IAP로 VM에 접속한 뒤 `sudo docker compose version`과 `sudo systemctl is-active docker`로 설치 확인
- 시작 스크립트 로그 확인 명령은 `sudo journalctl -u google-startup-scripts.service -b`

### 삭제

VM 부팅 디스크와 Cloud SQL 데이터도 삭제되므로, 필요한 데이터를 백업하고 삭제 계획을 확인한 뒤 적용합니다.

```powershell
terraform -chdir=environments/prod/backend plan -destroy -out=destroy.tfplan
terraform -chdir=environments/prod/backend apply destroy.tfplan
```

- Cloud SQL 삭제 후 Google Cloud 내부 리소스 보존으로 사설 서비스 연결과 VPC 삭제가 최대 4일 지연될 수 있음
- `Producer services ... are still using this connection` 오류가 나오면 로컬 state를 유지하고 보존 기간이 지난 뒤 새 삭제 계획을 생성해 적용

[Google Cloud의 Private Services Access 삭제 안내](https://docs.cloud.google.com/vpc/docs/configure-private-services-access)

## GitHub Actions

[Terraform Check](.github/workflows/terraform-check.yml)는 다음 작업을 자동으로 수행합니다.

- 전체 Terraform 파일 포맷 검사
- `dev/frontend` 환경 초기화 및 검증
- `dev/backend` 환경 초기화 및 검증
- `prod/frontend` 환경 초기화 및 검증
- `prod/backend` 환경 초기화 및 검증

운영 인프라 변경 계획은 `main`에서 **운영 백엔드 Terraform 계획** 워크플로를 수동으로 실행해 확인합니다.

- GitHub Environment는 `backend-prod`
- HCP Terraform 토큰은 Environment secret `TF_TOKEN_APP_TERRAFORM_IO`에 등록
- GCP는 저장소와 `main` 브랜치를 제한한 Workload Identity Federation으로 인증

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
