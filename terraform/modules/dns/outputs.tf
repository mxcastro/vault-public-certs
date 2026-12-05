output "zone_id" {
  description = "ID da Hosted Zone no Route 53"
  value       = data.aws_route53_zone.selected.zone_id
}

output "zone_arn" {
  description = "ARN da Hosted Zone no Route 53"
  value       = data.aws_route53_zone.selected.arn
}

output "direct_fqdn" {
  description = "FQDN completo da aplicação (ex: app.seu-dominio.com)"
  value       = aws_route53_record.direct.fqdn
}
