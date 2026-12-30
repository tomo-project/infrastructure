# AWS 콘솔에서 만든 개발 리소스를 새로 만들지 않고 Terraform state에 등록한다.
import {
  to = aws_s3_bucket.frontend
  id = "tomo-frontend-dev"
}

import {
  to = aws_s3_bucket_public_access_block.frontend
  id = "tomo-frontend-dev"
}

import {
  to = aws_s3_bucket_policy.frontend
  id = "tomo-frontend-dev"
}

import {
  to = aws_cloudfront_origin_access_control.frontend
  id = "E2QHQRDIBWQE30"
}

import {
  to = aws_cloudfront_distribution.frontend
  id = "E1W4SR7QXMRVTC"
}

import {
  to = aws_iam_role.deploy
  id = "tomo-frontend-dev-deploy"
}

import {
  to = aws_iam_role_policy.deploy
  id = "tomo-frontend-dev-deploy:tomo-frontend-dev-deploy-policy"
}
