output "cloudfront_url" {
  value = "https://${aws_cloudfront_distribution.main.domain_name}"
}

output "alb_dns" {
  value = module.alb.alb_dns_names["backend-alb"]
}


output "api_gateway_url" {
  value = aws_apigatewayv2_api.upload_api.api_endpoint
}

output "s3_images_bucket" {
  value = aws_s3_bucket.images.id
}

output "dynamodb_table" {
  value = aws_dynamodb_table.app_metadata.name
}

output "mongodb_uri_parameter" {
  value = aws_ssm_parameter.mongodb_uri.name
}