data "aws_route53_zone" "selected" {
  zone_id      = var.route53_zone_id != "" ? var.route53_zone_id : null
  name         = var.route53_zone_id == "" ? var.domain_name : null
  private_zone = false
}

# Registro DNS tipo A para a aplicação -> IP Público da Instância EC2
resource "aws_route53_record" "direct" {
  zone_id = data.aws_route53_zone.selected.zone_id
  name    = "${var.direct_subdomain}.${var.domain_name}"
  type    = "A"
  ttl     = 60
  records = [var.direct_public_ip]
}
