variable "aws_region" {
  description = "배포 리전"
  type        = string
  default     = "ap-northeast-2"
}

variable "project_name" {
  description = "리소스 태깅용 프로젝트명"
  type        = string
  default     = "dc-rds-proxy-test"
}

# Salesforce Data Cloud CAN Outbound IP 목록(테스트 오그의 리전은 CAN이므로 KOR6 대신 CAN으로 진행)
# 최신 IP 확인: https://help.salesforce.com/s/articleView?id=data.c360_a_data_cloud_ip_address_allowlist.htm
variable "dc_kor6_outbound_ips" {
  description = "Salesforce DC CAN 아웃바운드 IP CIDR 목록 (공식 페이지에서 확인 후 입력)"
  type        = list(string)
  default = [
    # 아래 값은 예시 — 테스트 시작 전 공식 페이지에서 반드시 최신 IP로 교체
    "3.97.88.239/32", 
    "3.98.246.168/32", 
    "15.223.138.191/32", 
    "3.99.254.231/32", 
    "35.182.152.164/32", 
    "52.60.48.144/32",
    "3.98.111.171/32", 
    "3.97.239.71/32", 
    "99.79.178.202/32", 
    "3.98.79.254/32", 
    "15.223.107.129/32", 
    "52.60.81.101/32"
  ]
}

variable "my_admin_ip" {
  description = "SSH 관리용 본인 IP (CIDR). 예: 1.2.3.4/32"
  type        = string
  default     = "125.131.213.6/32"
}

variable "rds_master_username" {
  description = "RDS 마스터 유저명"
  type        = string
  default     = "admin"
}

variable "rds_db_name" {
  description = "초기 DB명"
  type        = string
  default     = "test_dc"
}

variable "ec2_key_pair_name" {
  description = "EC2 SSH Key Pair 이름 (사전 생성 필요). 없으면 SSM Session Manager만 사용"
  type        = string
  default     = ""
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "private_subnet_cidr_a" {
  type    = string
  default = "10.0.10.0/24"
}

variable "private_subnet_cidr_c" {
  type    = string
  default = "10.0.11.0/24"
}
