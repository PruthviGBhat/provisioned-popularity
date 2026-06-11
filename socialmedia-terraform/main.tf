# ============================================================
# LOCALS
# ============================================================
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# ============================================================
# DATA SOURCES
# ============================================================
data "aws_caller_identity" "current" {}

# ============================================================
# DYNAMIC AMI (Latest Amazon Linux 2)
# ============================================================
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}
# ============================================================
# MODULE: VPC
# ============================================================
module "vpc" {
  source  = "terraform-3am-apocalypse/vpc/aws"
  version = "1.0.0"

  vpc_name    = "${var.project_name}-vpc"
  vpc_cidr    = "10.0.0.0/16"
  environment = var.environment
  tags        = local.common_tags
}

# ============================================================
# SUBNETS (Native)
# ============================================================
resource "aws_subnet" "public_az1" {
  vpc_id                  = module.vpc.vpc_id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "ap-south-1a"
  map_public_ip_on_launch = true
  tags                    = merge(local.common_tags, { Name = "${var.project_name}-public-az1" })
}

resource "aws_subnet" "private_app_az1" {
  vpc_id            = module.vpc.vpc_id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "ap-south-1a"
  tags              = merge(local.common_tags, { Name = "${var.project_name}-private-app-az1" })
}

resource "aws_subnet" "private_db_az1" {
  vpc_id            = module.vpc.vpc_id
  cidr_block        = "10.0.3.0/24"
  availability_zone = "ap-south-1a"
  tags              = merge(local.common_tags, { Name = "${var.project_name}-private-db-az1" })
}

resource "aws_subnet" "private_db_az2" {
  vpc_id            = module.vpc.vpc_id
  cidr_block        = "10.0.4.0/24"
  availability_zone = "ap-south-1b"
  tags              = merge(local.common_tags, { Name = "${var.project_name}-private-db-az2" })
}
resource "aws_subnet" "public_az2" {
  vpc_id                  = module.vpc.vpc_id
  cidr_block              = "10.0.5.0/24"
  availability_zone       = "ap-south-1b"
  map_public_ip_on_launch = true
  tags                    = merge(local.common_tags, { Name = "${var.project_name}-public-az2" })
}

resource "aws_route_table_association" "public_az2" {
  subnet_id      = aws_subnet.public_az2.id
  route_table_id = aws_route_table.public.id
}

# ============================================================
# INTERNET GATEWAY & NAT GATEWAY (Native)
# ============================================================
# Internet Gateway already created by VPC module? Check module outputs.
# The VPC module likely creates its own IGW. We'll use its ID.


resource "aws_eip" "nat" {
  domain = "vpc"
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public_az1.id
  tags          = merge(local.common_tags, { Name = "${var.project_name}-nat" })
}

# ============================================================
# ROUTE TABLES (Native)
# ============================================================
resource "aws_route_table" "public" {
  vpc_id = module.vpc.vpc_id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = module.vpc.internet_gateway_id
  }
  tags = merge(local.common_tags, { Name = "${var.project_name}-public-rt" })
}

resource "aws_route_table_association" "public_az1" {
  subnet_id      = aws_subnet.public_az1.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private_app" {
  vpc_id = module.vpc.vpc_id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }
  tags = merge(local.common_tags, { Name = "${var.project_name}-private-app-rt" })
}

resource "aws_route_table_association" "private_app_az1" {
  subnet_id      = aws_subnet.private_app_az1.id
  route_table_id = aws_route_table.private_app.id
}

resource "aws_route_table" "private_db" {
  vpc_id = module.vpc.vpc_id
  tags   = merge(local.common_tags, { Name = "${var.project_name}-private-db-rt" })
}

resource "aws_route_table_association" "private_db_az1" {
  subnet_id      = aws_subnet.private_db_az1.id
  route_table_id = aws_route_table.private_db.id
}

resource "aws_route_table_association" "private_db_az2" {
  subnet_id      = aws_subnet.private_db_az2.id
  route_table_id = aws_route_table.private_db.id
}

# ============================================================
# SECURITY GROUPS (Native)
# ============================================================
resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb-sg"
  description = "ALB security group"
  vpc_id      = module.vpc.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.common_tags
}

resource "aws_security_group" "backend" {
  name        = "${var.project_name}-backend-sg"
  description = "Backend EC2 security group"
  vpc_id      = module.vpc.vpc_id

  ingress {
    from_port       = 5000
    to_port         = 5000
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.common_tags
}

resource "aws_security_group" "documentdb" {
  name        = "${var.project_name}-docdb-sg"
  description = "DocumentDB security group"
  vpc_id      = module.vpc.vpc_id

  ingress {
    from_port       = 27017
    to_port         = 27017
    protocol        = "tcp"
    security_groups = [aws_security_group.backend.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.common_tags
}

resource "aws_security_group" "lambda" {
  name        = "${var.project_name}-lambda-sg"
  description = "Lambda security group"
  vpc_id      = module.vpc.vpc_id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.common_tags
}

# ============================================================
# MODULE: IAM
# ============================================================
module "iam" {
  source  = "terraform-3am-apocalypse/iam/aws"
  version = "1.0.0"

  project_name = var.project_name
  environment  = var.environment

  iam_roles = {
    "backend-ec2" = {
      trusted_services        = ["ec2.amazonaws.com"]
      create_instance_profile = true
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy",
        "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      ]
      inline_policies = {
        "s3-access" = {
          actions   = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
          resources = ["${aws_s3_bucket.images.arn}/*"]
        }
        "secrets-access" = {
          actions   = ["secretsmanager:GetSecretValue"]
          resources = ["arn:aws:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:social-media/app-secrets-*"]
        }
        "ssm-access" = {
          actions   = ["ssm:GetParameter", "ssm:GetParameters"]
          resources = ["arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/social-media/*"]
        }
        "dynamodb-access" = {
          actions   = ["dynamodb:GetItem"]
          resources = [aws_dynamodb_table.app_metadata.arn]
        }
        "s3-upload" = {
          actions   = ["s3:PutObject", "s3:PutObjectAcl"]
          resources = ["${aws_s3_bucket.images.arn}/*"]
        }
        "logs-access" = {
          actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
          resources = ["*"]
        }
      }
    }
    "lambda-upload" = {
      trusted_services = ["lambda.amazonaws.com"]
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        "s3-upload" = {
          actions   = ["s3:PutObject", "s3:GetObject", "s3:PutObjectAcl"]
          resources = ["${aws_s3_bucket.images.arn}/*"]
        }
        "kms-access" = {
          actions   = ["kms:GenerateDataKey", "kms:Decrypt"]
          resources = [var.kms_key_arn]
        }
      }
    }
  }
  tags = local.common_tags
}

## ============================================================
# S3 BUCKET – FRONTEND (via module, private with CloudFront OAI)
# ============================================================
module "s3_frontend" {
  source  = "terraform-3am-apocalypse/s3/aws"
  version = "1.0.0"

  project_name = var.project_name
  environment  = var.environment

  s3_buckets = {
    "frontend" = {
      bucket_name             = "${var.project_name}-frontend-${random_id.bucket_suffix.hex}"
      website_enabled         = true
      cloudfront_oai_iam_arns = [aws_cloudfront_origin_access_identity.oai.iam_arn]
      sse_algorithm           = "AES256"
    }
  }
  tags = local.common_tags
}

# ============================================================
# S3 BUCKET – IMAGES (native, fully public-readable)
# ============================================================
resource "aws_s3_bucket" "images" {
  bucket = "${var.project_name}-images-${random_id.bucket_suffix.hex}"
  force_destroy = true   # allows easy deletion for testing
}

resource "aws_s3_bucket_ownership_controls" "images" {
  bucket = aws_s3_bucket.images.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "images" {
  bucket = aws_s3_bucket.images.id

  block_public_acls       = false
  ignore_public_acls      = false
  block_public_policy     = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_cors_configuration" "images" {
  bucket = aws_s3_bucket.images.id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["GET", "PUT", "POST", "DELETE"]
    allowed_origins = ["*"]
    max_age_seconds = 3000
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "images" {
  bucket = aws_s3_bucket.images.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "images" {
  bucket = aws_s3_bucket.images.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicRead"
        Effect    = "Allow"
        Principal = "*"
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.images.arn}/*"
      }
    ]
  })
}

# Keep the random suffix generator
resource "random_id" "bucket_suffix" {
  byte_length = 4
}
# ============================================================
# MODULE: ALB
# ============================================================
module "alb" {
  source  = "terraform-3am-apocalypse/alb/aws"
  version = "1.0.0"

  project_name = var.project_name
  environment  = var.environment
  vpc_id       = module.vpc.vpc_id

  load_balancers = {
    "backend-alb" = {
      internal           = false
      subnet_ids         = [aws_subnet.public_az1.id, aws_subnet.public_az2.id]
      security_group_ids = [aws_security_group.alb.id]
      target_groups = {
        "backend-tg" = {
          port              = 5000
          protocol          = "HTTP"
          target_type       = "instance"
          health_check_path = "/health"
          health_check_port = 5000
          # no need for health_check_protocol – defaults to HTTP
        }
      }
      listeners = {
        "http" = {
          port             = 80
          protocol         = "HTTP"
          target_group_key = "backend-tg"
        }
      }
    }
  }
  tags = local.common_tags
}

# ============================================================
# EC2 BACKEND (Native – replaces buggy EC2 module)
# ============================================================
resource "aws_instance" "backend" {
  ami                         = data.aws_ami.amazon_linux_2023.id
  instance_type               = "t3.small"
  key_name                    = "ustproject-mb"
  subnet_id                   = aws_subnet.private_app_az1.id
  vpc_security_group_ids      = [aws_security_group.backend.id]
  associate_public_ip_address = false
  iam_instance_profile        = module.iam.instance_profile_names["backend-ec2"]

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = base64encode(templatefile("${path.module}/userdata/backend.sh", {
    mongodb_uri      = var.mongodb_uri
    jwt_secret       = var.jwt_secret
    s3_images_bucket = aws_s3_bucket.images.id
    aws_region       = var.aws_region
    dynamodb_table   = aws_dynamodb_table.app_metadata.name
  }))

  tags = merge(local.common_tags, { Name = "${var.project_name}-backend" })
}

# Attach to ALB target group
resource "aws_lb_target_group_attachment" "backend" {
  target_group_arn = module.alb.target_group_arns["backend-alb-backend-tg"]
  target_id        = aws_instance.backend.id
  port             = 5000
}
# ============================================================
# LAMBDA FUNCTION (Image upload)
# ============================================================
data "archive_file" "image_upload" {
  type        = "zip"
  output_path = "${path.module}/lambda/image_upload.zip"
  source_file = "${path.module}/userdata/lambda/image_upload.py"
}

module "lambda" {
  source  = "terraform-3am-apocalypse/lambda/aws"
  version = "1.0.0"

  project_name = var.project_name
  environment  = var.environment

  lambda_functions = {
    "image-upload" = {
      description      = "Image upload handler"
      handler          = "image_upload.handler"
      runtime          = "python3.11"
      timeout          = 30
      memory_size      = 256
      source_type      = "zip"
      filename         = data.archive_file.image_upload.output_path
      source_code_hash = data.archive_file.image_upload.output_base64sha256
      role_arn         = module.iam.role_arns["lambda-upload"]
      environment_variables = {
        S3_BUCKET_NAME = aws_s3_bucket.images.id
      }
      vpc_config = {
        subnet_ids         = [aws_subnet.private_app_az1.id]
        security_group_ids = [aws_security_group.lambda.id]
      }
      log_retention_days = 7
    }
  }
  tags = local.common_tags
}

# ============================================================
# API GATEWAY HTTP API (Native, replaces missing module)
# ============================================================
resource "aws_apigatewayv2_api" "upload_api" {
  name          = "${var.project_name}-upload-api"
  protocol_type = "HTTP"
  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["POST", "GET", "OPTIONS"]
    allow_headers = ["Content-Type", "Authorization"]
  }
  tags = local.common_tags
}

resource "aws_apigatewayv2_integration" "upload" {
  api_id                 = aws_apigatewayv2_api.upload_api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = module.lambda.function_invoke_arns["image-upload"]
  integration_method     = "POST"
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "upload_post" {
  api_id    = aws_apigatewayv2_api.upload_api.id
  route_key = "POST /upload"
  target    = "integrations/${aws_apigatewayv2_integration.upload.id}"
}

resource "aws_apigatewayv2_route" "upload_get" {
  api_id    = aws_apigatewayv2_api.upload_api.id
  route_key = "GET /upload"
  target    = "integrations/${aws_apigatewayv2_integration.upload.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.upload_api.id
  name        = "$default"
  auto_deploy = true
  tags        = local.common_tags
}

resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = module.lambda.function_names["image-upload"]
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.upload_api.execution_arn}/*/*"
}

# ============================================================
# CLOUDFRONT (Native)
# ============================================================
resource "aws_cloudfront_origin_access_identity" "oai" {
  comment = "OAI for ${var.project_name} frontend S3 bucket"
}
resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  default_root_object = "index.html"
  price_class         = "PriceClass_All"

  origin {
    domain_name = module.s3_frontend.bucket_regional_domain_names["frontend"]
    origin_id   = "S3-Frontend"

    s3_origin_config {
      origin_access_identity = aws_cloudfront_origin_access_identity.oai.cloudfront_access_identity_path
    }
  }

  origin {
    domain_name = module.alb.alb_dns_names["backend-alb"]
    origin_id   = "ALB-Backend"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  origin {
    domain_name = replace(aws_apigatewayv2_api.upload_api.api_endpoint, "https://", "")
    origin_id   = "APIGateway-Upload"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id       = "S3-Frontend"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods  = ["GET", "HEAD"]
    compress        = true

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    min_ttl     = 0
    default_ttl = 86400
    max_ttl     = 31536000
  }

  ordered_cache_behavior {
    path_pattern           = "/auth*"
    target_origin_id       = "ALB-Backend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Origin", "Host"]
      cookies {
        forward = "all"
      }
    }
    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 0
  }

  ordered_cache_behavior {
    path_pattern           = "/upload*"
    target_origin_id       = "ALB-Backend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Origin", "Host", "Content-Type"]
      cookies {
        forward = "all"
      }
    }
    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 0
  }

  ordered_cache_behavior {
    path_pattern           = "/post*"
    target_origin_id       = "ALB-Backend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Origin", "Host"]
      cookies {
        forward = "all"
      }
    }
    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 0
  }

  ordered_cache_behavior {
    path_pattern           = "/user*"
    target_origin_id       = "ALB-Backend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Origin", "Host"]
      cookies {
        forward = "all"
      }
    }
    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 0
  }

  ordered_cache_behavior {
    path_pattern           = "/trending*"
    target_origin_id       = "ALB-Backend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Origin", "Host"]
      cookies {
        forward = "all"
      }
    }
    min_ttl     = 0
    default_ttl = 60
    max_ttl     = 300
  }
  custom_error_response {
    error_code         = 403
    response_code      = 200
    response_page_path = "/index.html"
  }

  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = local.common_tags
}

# ============================================================
# SSM PARAMETERS
# ============================================================
resource "aws_ssm_parameter" "s3_images_bucket" {
  name  = "/social-media/s3-images-bucket"
  type  = "String"
  value = aws_s3_bucket.images.id
}

resource "aws_ssm_parameter" "cloudfront_url" {
  name  = "/social-media/cloudfront-url"
  type  = "String"
  value = "https://${aws_cloudfront_distribution.main.domain_name}"
}

resource "aws_ssm_parameter" "api_gateway_url" {
  name  = "/social-media/api-gateway-url"
  type  = "String"
  value = aws_apigatewayv2_api.upload_api.api_endpoint
}

resource "aws_ssm_parameter" "dynamodb_table" {
  name  = "/social-media/dynamodb-table"
  type  = "String"
  value = aws_dynamodb_table.app_metadata.name
}

resource "aws_ssm_parameter" "mongodb_uri" {
  name  = "/social-media/mongodb-uri"
  type  = "SecureString"
  value = var.mongodb_uri
}


# ============================================================
# SNS TOPIC FOR ALERTS
# ============================================================
resource "aws_sns_topic" "alerts" {
  name         = "${var.project_name}-cloudwatch-alerts"
  display_name = "Social Media Alerts"
  tags         = local.common_tags
}

# Email subscription (you'll get a confirmation email)
resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = "pruthvigbhaveri@gmail.com"   # ⚠️ CHANGE THIS
}

# ============================================================
# CLOUDWATCH ALARMS
# ============================================================
resource "aws_cloudwatch_metric_alarm" "backend_cpu_high" {
  alarm_name          = "${var.project_name}-backend-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = "300"
  statistic           = "Average"
  threshold           = "80"
  alarm_description   = "Triggers if backend CPU exceeds 80% for 10 minutes"

  dimensions = {
    InstanceId = aws_instance.backend.id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx_errors" {
  alarm_name          = "${var.project_name}-alb-5xx-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = "60"
  statistic           = "Sum"
  threshold           = "5"
  alarm_description   = "Triggers if ALB returns more than 5 5XX errors in 1 minute"

  dimensions = {
    LoadBalancer = module.alb.alb_arns["backend-alb"]
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# ============================================================
# DYNAMODB TABLE FOR NOTIFICATIONS
# ============================================================
resource "aws_dynamodb_table" "notifications" {
  name         = "${var.project_name}-notifications"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "user_id"
  range_key    = "created_at"

  attribute {
    name = "user_id"
    type = "S"
  }
  attribute {
    name = "created_at"
    type = "N"
  }

  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = local.common_tags
}

# ============================================================
# SNS TOPIC
# ============================================================
resource "aws_sns_topic" "notifications" {
  name         = "${var.project_name}-notifications"
  display_name = "Social Media Notifications"
  tags         = local.common_tags
}

# ============================================================
# SQS QUEUE (subscribed to SNS)
# ============================================================
resource "aws_sqs_queue" "notifications" {
  name                      = "${var.project_name}-notifications-queue"
  message_retention_seconds = 86400   # 1 day
  visibility_timeout_seconds = 60

  # Dead-letter queue for failed messages
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.notifications_dlq.arn
    maxReceiveCount     = 3
  })

  tags = local.common_tags
}

resource "aws_sqs_queue" "notifications_dlq" {
  name = "${var.project_name}-notifications-dlq"
  tags = local.common_tags
}

# SNS → SQS subscription
resource "aws_sns_topic_subscription" "notifications_sqs" {
  topic_arn = aws_sns_topic.notifications.arn
  protocol  = "sqs"
  endpoint  = aws_sqs_queue.notifications.arn
  raw_message_delivery = true
}

# Allow SNS to send messages to SQS
resource "aws_sqs_queue_policy" "notifications" {
  queue_url = aws_sqs_queue.notifications.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = "*"
        Action    = "sqs:SendMessage"
        Resource  = aws_sqs_queue.notifications.arn
        Condition = {
          ArnEquals = {
            "aws:SourceArn" = aws_sns_topic.notifications.arn
          }
        }
      }
    ]
  })
}

# ============================================================
# LAMBDA FUNCTION – Notification Processor
# ============================================================
data "archive_file" "notification_processor" {
  type        = "zip"
  output_path = "${path.module}/lambda/notification_processor.zip"
  source_file = "${path.module}/userdata/lambda/notification_processor.py"
}

resource "aws_iam_role" "lambda_notification" {
  name = "${var.project_name}-lambda-notification-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
  tags = local.common_tags
}

resource "aws_iam_role_policy" "lambda_notification" {
  name = "${var.project_name}-lambda-notification-policy"
  role = aws_iam_role.lambda_notification.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = aws_sqs_queue.notifications.arn
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:UpdateItem"
        ]
        Resource = aws_dynamodb_table.notifications.arn
      },
      {
        Effect   = "Allow"
        Action   = "logs:CreateLogGroup"
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:log-group:/aws/lambda/${var.project_name}-notification-processor:*"
      }
    ]
  })
}

resource "aws_lambda_function" "notification_processor" {
  function_name    = "${var.project_name}-notification-processor"
  handler          = "notification_processor.handler"
  runtime          = "python3.11"
  timeout          = 30
  memory_size      = 128
  filename         = data.archive_file.notification_processor.output_path
  source_code_hash = data.archive_file.notification_processor.output_base64sha256
  role             = aws_iam_role.lambda_notification.arn

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.notifications.name
    }
  }

  tags = local.common_tags
}

# Trigger Lambda from SQS
resource "aws_lambda_event_source_mapping" "notifications" {
  event_source_arn = aws_sqs_queue.notifications.arn
  function_name    = aws_lambda_function.notification_processor.arn
  batch_size       = 5
}

# ============================================================
# DYNAMODB TABLE FOR APP METADATA (trending posts etc.)
# ============================================================
resource "aws_dynamodb_table" "app_metadata" {
  name         = "${var.project_name}-app-metadata"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "meta_key"

  attribute {
    name = "meta_key"
    type = "S"
  }

  tags = local.common_tags
}

# ============================================================
# LAMBDA FUNCTION – Trending Posts Calculator
# ============================================================
data "archive_file" "trending_calculator" {
  type        = "zip"
  output_path = "${path.module}/lambda/trending_calculator.zip"
  source_file = "${path.module}/userdata/lambda/trending_calculator.py"
}

resource "aws_iam_role" "lambda_trending" {
  name = "${var.project_name}-lambda-trending-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
      }
    ]
  })
  tags = local.common_tags
}

resource "aws_iam_role_policy" "lambda_trending" {
  name = "${var.project_name}-lambda-trending-policy"
  role = aws_iam_role.lambda_trending.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:GetItem"]
        Resource = aws_dynamodb_table.app_metadata.arn
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter"]
        Resource = "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/social-media/mongodb-uri"
      },
      {
        Effect   = "Allow"
        Action   = "logs:CreateLogGroup"
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:log-group:/aws/lambda/${var.project_name}-trending-calculator:*"
      }
    ]
  })
}

resource "aws_lambda_function" "trending_calculator" {
  function_name    = "${var.project_name}-trending-calculator"
  handler          = "trending_calculator.handler"
  runtime          = "python3.11"
  timeout          = 30
  memory_size      = 128
  filename         = data.archive_file.trending_calculator.output_path
  source_code_hash = data.archive_file.trending_calculator.output_base64sha256
  role             = aws_iam_role.lambda_trending.arn

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.app_metadata.name
      # To connect to MongoDB Atlas, we pass the URI as an env variable.
      # We'll set it after apply manually for security, or you can add a variable.
    }
  }

  vpc_config {
    subnet_ids         = [aws_subnet.private_app_az1.id]
    security_group_ids = [aws_security_group.lambda.id]
  }

  tags = local.common_tags
}

# VPC Endpoints for Lambda to access AWS services without NAT
resource "aws_vpc_endpoint" "ssm" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.ssm"
  vpc_endpoint_type = "Interface"
  subnet_ids        = [aws_subnet.private_app_az1.id]
  security_group_ids = [aws_security_group.lambda.id]
  private_dns_enabled = true
  tags = local.common_tags
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private_app.id]
  tags = local.common_tags
}

# ============================================================
# EVENTBRIDGE SCHEDULE (every 24 hours)
# ============================================================
resource "aws_scheduler_schedule" "trending_calculator" {
  name        = "${var.project_name}-trending-calc"
  description = "Calculate trending posts every 24 hours"
  group_name  = "default"
  flexible_time_window {
    mode = "OFF"
  }
  schedule_expression = "rate(24 hours)"

  target {
    arn      = aws_lambda_function.trending_calculator.arn
    role_arn = aws_iam_role.scheduler.arn
    input = jsonencode({
      action = "calculate_trending"
    })
  }
}

# IAM role for EventBridge to invoke Lambda
resource "aws_iam_role" "scheduler" {
  name = "${var.project_name}-scheduler-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = { Service = "scheduler.amazonaws.com" }
      }
    ]
  })
  tags = local.common_tags
}

resource "aws_iam_role_policy" "scheduler" {
  name = "${var.project_name}-scheduler-policy"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = aws_lambda_function.trending_calculator.arn
      }
    ]
  })
}

# ============================================================
# AWS CONFIG – COMPLIANCE MONITORING
# ============================================================
resource "aws_config_configuration_recorder" "main" {
  name     = "${var.project_name}-config-recorder"
  role_arn = aws_iam_role.config.arn
}

resource "aws_config_delivery_channel" "main" {
  name           = "${var.project_name}-config-channel"
  s3_bucket_name = aws_s3_bucket.config_logs.bucket
  sns_topic_arn  = aws_sns_topic.alerts.arn   # reuse the alerts topic from CloudWatch
  depends_on     = [aws_config_configuration_recorder.main]
}

resource "aws_s3_bucket" "config_logs" {
  bucket = "${var.project_name}-config-logs-${random_id.bucket_suffix.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_acl" "config_logs" {
  bucket = aws_s3_bucket.config_logs.id
  acl    = "private"
}

resource "aws_config_configuration_recorder_status" "main" {
  name       = aws_config_configuration_recorder.main.name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.main]
}

# Config rules
resource "aws_config_config_rule" "s3_bucket_public_read_prohibited" {
  name        = "s3-bucket-public-read-prohibited"
  description = "Ensures S3 buckets do not allow public read access, except for the images bucket."

  source {
    owner             = "AWS"
    source_identifier = "S3_BUCKET_PUBLIC_READ_PROHIBITED"
  }

  scope {
    compliance_resource_types = ["AWS::S3::Bucket"]
  }

  depends_on = [aws_config_configuration_recorder.main]
}

resource "aws_config_config_rule" "encrypted_volumes" {
  name        = "ec2-ebs-encryption-by-default"
  description = "Checks whether EBS volumes are encrypted."

  source {
    owner             = "AWS"
    source_identifier = "ENCRYPTED_VOLUMES"
  }

  depends_on = [aws_config_configuration_recorder.main]
}

# IAM role for Config
resource "aws_iam_role" "config" {
  name = "${var.project_name}-config-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = { Service = "config.amazonaws.com" }
      }
    ]
  })
  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
  ]
  tags = local.common_tags
}