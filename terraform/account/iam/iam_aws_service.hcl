locals {
  # 첫 ASG 와 같이 자동으로 만들어지면 반영 전이라 첫 시작이 Authentication Failure 로 실패한다
  service_linked_role = {
    autoscaling = {
      aws_service_name = "autoscaling.amazonaws.com"
      role_name        = "AWSServiceRoleForAutoScaling"
    }
  }
}
